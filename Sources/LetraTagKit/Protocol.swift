import Foundation

/// Constants for the DYMO LetraTag LT-200B Bluetooth LE print protocol.
///
/// DYMO publishes no documentation. Everything here comes from community
/// reverse-engineering (ysfchn/dymo-bluetooth, alexhorn/lt200b,
/// thermal-label.github.io). Points where those sources disagree are exposed
/// in `EncodingOptions` so they can be calibrated against real hardware.
public enum LetraTag {
    /// Service UUID. Match on the `BE3DD650` prefix: one source says the second
    /// group may differ between units.
    public static let servicePrefix = "BE3DD650"
    public static let printRequestPrefix = "BE3DD651"  // write
    public static let printReplyPrefix = "BE3DD652"    // notify
    public static let serviceUUID = "BE3DD650-2B3D-42F1-99C1-F0F749DD0678"

    /// Advertised names look like "Letratag 10B41D8220FE".
    public static let namePrefixes = ["letratag", "dymo lt", "lt-200b"]

    /// Print head height in dots (bits per feed column).
    public static let headDots = 32
    /// Max body bytes per chunk (the index byte is extra).
    public static let chunkSize = 500
}

/// Hardware-dependent knobs where the reverse-engineering sources disagree.
public struct EncodingOptions: Codable, Hashable, Sendable {
    /// Map image row 0 to head position 31 rather than 0.
    /// Default `true` + `rowOffset = 1` reproduces ysfchn/dymo-bluetooth byte-for-byte.
    public var flipVertical: Bool
    /// Head positions to skip before image row 0.
    public var rowOffset: Int
    /// ysfchn (and the vendor app, per its comments) skip chunk index 27.
    public var skipChunkIndex27: Bool

    public init(flipVertical: Bool = true, rowOffset: Int = 1, skipChunkIndex27: Bool = true) {
        self.flipVertical = flipVertical
        self.rowOffset = rowOffset
        self.skipChunkIndex27 = skipChunkIndex27
    }
}

/// Result notification: `1B 52 <code>`.
public struct PrinterResult: Equatable, Sendable, CustomStringConvertible {
    public let code: UInt8

    public init(code: UInt8) { self.code = code }

    public init?(notification data: Data) {
        let b = [UInt8](data)
        guard b.count >= 3, b[0] == 0x1B, b[1] == 0x52 else { return nil }
        code = b[2]
    }

    /// 1 ("Printing") can come before the final result. A LetraTag 200B sends 0 ("Printed") once, as the final result.
    public var isProgress: Bool { code == 1 }
    public var isSuccess: Bool { code == 0 || code == 1 || code == 3 }

    public var description: String {
        switch code {
        case 0: return "Printed"
        case 1: return "Printing"
        case 2: return "Print failed"
        case 3: return "Printed (battery low)"
        case 4: return "Print cancelled"
        case 5: return "Print failed"
        case 6: return "Battery too low to print"
        case 7: return "No cassette"
        default: return "Unknown printer status (\(code))"
        }
    }
}

/// A 1-bit label image. `width` is in feed columns, `height` in head rows (≤ 32).
public struct LabelBitmap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// Row-major, row 0 = top edge of the label. `true` = black.
    public var pixels: [Bool]

    public init(width: Int, height: Int, pixels: [Bool]? = nil) {
        precondition(height <= LetraTag.headDots)
        self.width = width
        self.height = height
        self.pixels = pixels ?? Array(repeating: false, count: width * height)
    }

    public subscript(x: Int, y: Int) -> Bool {
        get { pixels[y * width + x] }
        set { pixels[y * width + x] = newValue }
    }

    public var isBlank: Bool { !pixels.contains(true) }
}

public enum JobBuilder {
    /// 4 bytes per feed column; within a column, head position q is byte q/8, bit q%8 (LSB-first).
    public static func encodeColumns(_ bitmap: LabelBitmap, options: EncodingOptions) -> Data {
        var out = Data(count: bitmap.width * 4)
        out.withUnsafeMutableBytes { raw in
            let buf = raw.bindMemory(to: UInt8.self)
            for x in 0..<bitmap.width {
                for y in 0..<bitmap.height where bitmap[x, y] {
                    var q = y + options.rowOffset
                    guard (0..<LetraTag.headDots).contains(q) else { continue }
                    if options.flipVertical { q = LetraTag.headDots - 1 - q }
                    buf[x * 4 + q / 8] |= UInt8(1 << (q % 8))
                }
            }
        }
        return out
    }

    /// Job body: START, PRINT_DATA, FORM_FEED, STATUS, END.
    public static func body(columnData: Data, columns: Int) -> Data {
        var d = Data([0x1B, 0x73, 0x9A, 0x02, 0x00, 0x00])            // ESC s: start
        d.append(contentsOf: [0x1B, 0x44, 0x01, 0x02])                 // ESC D: print data
        d.appendLE32(UInt32(columns))
        d.appendLE32(UInt32(LetraTag.headDots))
        d.append(columnData)
        d.append(contentsOf: [0x1B, 0x45])                             // ESC E: form feed
        d.append(contentsOf: [0x1B, 0x41])                             // ESC A: status
        d.append(contentsOf: [0x1B, 0x51])                             // ESC Q: end
        return d
    }

    /// `FF F0 12 34 <len u32 LE> <checksum>`; the checksum is the low byte of the sum of the first 8 bytes.
    public static func header(bodyLength: Int) -> Data {
        var h = Data([0xFF, 0xF0, 0x12, 0x34])
        h.appendLE32(UInt32(bodyLength))
        let sum = h.reduce(0) { $0 + Int($1) }
        h.append(UInt8(sum & 0xFF))
        return h
    }

    /// Wire packets: the header, then chunks of `[index] + ≤chunkSize bytes`, with `12 34` after the last chunk.
    /// Keep `index + body + 12 34` within one ATT packet (MTU − 3) so no chunk becomes a multi-part "long write".
    public static func packets(body: Data, options: EncodingOptions, chunkSize: Int = LetraTag.chunkSize) -> [Data] {
        let chunkSize = max(16, min(chunkSize, LetraTag.chunkSize))
        var packets = [header(bodyLength: body.count)]
        let bytes = [UInt8](body)
        var i = 0
        var start = 0
        while start < bytes.count {
            let end = min(start + chunkSize, bytes.count)
            let index = (options.skipChunkIndex27 && i >= 27) ? i + 1 : i
            var chunk = Data([UInt8(truncatingIfNeeded: index)])
            chunk.append(contentsOf: bytes[start..<end])
            if end == bytes.count { chunk.append(contentsOf: [0x12, 0x34]) }
            packets.append(chunk)
            start = end
            i += 1
        }
        return packets
    }

    /// Bitmap to wire packets in one call.
    public static func packets(for bitmap: LabelBitmap, options: EncodingOptions, chunkSize: Int = LetraTag.chunkSize) -> [Data] {
        let cols = encodeColumns(bitmap, options: options)
        return packets(body: body(columnData: cols, columns: bitmap.width), options: options, chunkSize: chunkSize)
    }
}

extension Data {
    mutating func appendLE32(_ v: UInt32) {
        append(contentsOf: [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)])
    }

    public var hexString: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}
