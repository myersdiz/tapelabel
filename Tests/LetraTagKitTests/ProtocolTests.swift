import XCTest
@testable import LetraTagKit

final class ProtocolTests: XCTestCase {
    func testHeaderChecksum() {
        // Body length 420 = 0x1A4; sum(FF F0 12 34 A4 01) = 730 -> 0xDA
        XCTAssertEqual([UInt8](JobBuilder.header(bodyLength: 420)), [0xFF, 0xF0, 0x12, 0x34, 0xA4, 0x01, 0x00, 0x00, 0xDA])
    }

    func testDefaultEncodingMatchesYsfchnCanvas() {
        // ysfchn: row y -> byte 3 - (y+1)/8, mask 1 << (7 - (y+1)%8)
        for y in 0..<30 {
            var bm = LabelBitmap(width: 1, height: 30)
            bm[0, y] = true
            let bytes = [UInt8](JobBuilder.encodeColumns(bm, options: EncodingOptions()))
            var expected: [UInt8] = [0, 0, 0, 0]
            expected[3 - (y + 1) / 8] = UInt8(1 << (7 - (y + 1) % 8))
            XCTAssertEqual(bytes, expected, "row \(y)")
        }
    }

    func testAlexhornEncoding() {
        // alexhorn: packbits little-endian, position x -> byte x/8, bit x%8
        let opts = EncodingOptions(flipVertical: false, rowOffset: 0)
        var bm = LabelBitmap(width: 1, height: 32)
        bm[0, 9] = true
        XCTAssertEqual([UInt8](JobBuilder.encodeColumns(bm, options: opts)), [0, 0x02, 0, 0])
    }

    func testBodyLayout() {
        let bm = LabelBitmap(width: 2, height: 30)
        let body = JobBuilder.body(columnData: JobBuilder.encodeColumns(bm, options: .init()), columns: 2)
        let b = [UInt8](body)
        XCTAssertEqual(Array(b[0..<6]), [0x1B, 0x73, 0x9A, 0x02, 0x00, 0x00])
        XCTAssertEqual(Array(b[6..<18]), [0x1B, 0x44, 0x01, 0x02, 2, 0, 0, 0, 32, 0, 0, 0])
        XCTAssertEqual(Array(b.suffix(6)), [0x1B, 0x45, 0x1B, 0x41, 0x1B, 0x51])
        XCTAssertEqual(b.count, 6 + 12 + 8 + 6)
    }

    func testChunkingAndIndexSkip() {
        let body = Data(repeating: 0xAA, count: 500 * 29 + 10)
        let packets = JobBuilder.packets(body: body, options: .init())
        XCTAssertEqual(packets.count, 1 + 30)
        XCTAssertEqual(packets[0].count, 9)
        XCTAssertEqual(packets[1].first, 0)
        XCTAssertEqual(packets[1].count, 501)
        XCTAssertEqual(packets[27].first, 26)
        XCTAssertEqual(packets[28].first, 28)   // 27 is skipped
        XCTAssertEqual(Array(packets.last!.suffix(2)), [0x12, 0x34])
        XCTAssertEqual(packets.last!.count, 1 + 10 + 2)

        let noSkip = JobBuilder.packets(body: body, options: .init(skipChunkIndex27: false))
        XCTAssertEqual(noSkip[28].first, 27)
    }

    func testSmallChunksFitOnePacket() {
        let body = Data(repeating: 0x55, count: 1000)
        let packets = JobBuilder.packets(body: body, options: .init(), chunkSize: 244 - 3)
        XCTAssertTrue(packets.allSatisfy { $0.count <= 244 })
        XCTAssertEqual(packets.dropFirst().reduce(0) { $0 + $1.count - 1 } - 2, 1000)   // minus index bytes and magic
        XCTAssertEqual(packets.dropFirst().map { $0.first! }, [0, 1, 2, 3, 4])
    }

    func testResultParsing() {
        XCTAssertEqual(PrinterResult(notification: Data([0x1B, 0x52, 0x03]))?.code, 3)
        XCTAssertTrue(PrinterResult(code: 3).isSuccess)
        XCTAssertFalse(PrinterResult(code: 6).isSuccess)
        XCTAssertNil(PrinterResult(notification: Data([0x00, 0x52, 0x00])))
    }

    func testRendererProducesInk() {
        let r = LabelRenderer.render(LabelDesign(name: "t", segments: [.text("Hello")]))
        XCTAssertEqual(r.bitmap.height, 30)
        XCTAssertGreaterThan(r.bitmap.width, 50)
        XCTAssertFalse(r.bitmap.isBlank)
        XCTAssertTrue(r.warnings.isEmpty, "\(r.warnings)")
    }

    func testAllTemplatesRender() {
        for t in LabelDesign.templates {
            let r = LabelRenderer.render(t)
            XCTAssertFalse(r.bitmap.isBlank, t.name)
        }
    }

    func testFixedLength() {
        var d = LabelDesign(name: "t", segments: [.text("Hi")])
        d.lengthMode = .fixed
        d.fixedLengthMM = 40
        let r = LabelRenderer.render(d)
        XCTAssertEqual(r.bitmap.width, Int((40 * 7.87).rounded(.up)))
    }
}
