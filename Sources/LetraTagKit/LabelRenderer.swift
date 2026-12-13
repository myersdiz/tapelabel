import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Physical geometry of the printer. Defaults are best guesses and can be calibrated in Settings.
public struct RenderSettings: Codable, Hashable, Sendable {
    /// Printable head rows (30 per ysfchn; the head has 32).
    public var printableRows: Int
    /// Feed columns per millimetre of tape.
    public var columnsPerMM: Double
    /// Feed columns per head row. Dots are about twice as tall as they are wide.
    public var stretch: Double

    public init(printableRows: Int = 30, columnsPerMM: Double = 7.87, stretch: Double = 2) {
        self.printableRows = printableRows
        self.columnsPerMM = columnsPerMM
        self.stretch = stretch
    }

    /// Head rows per millimetre (across the tape).
    public var rowsPerMM: Double { columnsPerMM / stretch }

    /// Head rows (dots) in one typographic point (1/72 inch).
    public var dotsPerPoint: Double { 25.4 / 72 * rowsPerMM }

    /// A font size in points, as head rows: the unit `Segment.fontSize` is stored in.
    public func dots(fromPoints points: Double) -> Double { points * dotsPerPoint }

    /// A font size in head rows, as points.
    public func points(fromDots dots: Double) -> Double { dots / dotsPerPoint }
}

/// Where one Element was drawn, in bitmap columns.
public struct ElementColumns: Equatable, Sendable {
    public var id: Segment.ID
    public var columns: Range<Int>
}

public struct RenderResult: Sendable {
    public var bitmap: LabelBitmap
    public var warnings: [String]
    public var lengthMM: Double
    /// Each drawn Element's columns, left to right as printed (mirroring included).
    /// Elements that draw nothing, such as empty text, are left out.
    public var elementColumns: [ElementColumns] = []

    /// The Element drawn at a bitmap column, or nil for margins, gaps and empty tape.
    public func element(atColumn column: Int) -> Segment.ID? {
        elementColumns.first { $0.columns.contains(column) }?.id
    }
}

/// Renders a `LabelDesign` into a 1-bit print bitmap.
///
/// Drawing happens in "logical" units where 1 unit = one head row, which is
/// square on paper. The context is scaled by `stretch` horizontally, so one
/// logical unit becomes `stretch` feed columns.
public enum LabelRenderer {
    private struct Placed {
        var segment: Segment
        var width: Double   // logical
        var draw: (CGContext, CGRect) -> Void
        /// Where colour emoji are drawn, given the Element's rect; they're dithered like photos.
        var emoji: (CGRect) -> [CGRect] = { _ in [] }
    }

    public static func render(_ design: LabelDesign, settings: RenderSettings = .init(), now: Date = Date()) -> RenderResult {
        let H = Double(settings.printableRows)
        let k = settings.stretch
        let mm = { (v: Double) in v * settings.columnsPerMM / k }   // mm -> logical
        var warnings: [String] = []

        let frameInset: Double = switch design.frame {
        case .none: 0
        case .double: 5
        case .monorail: 4   // clear of the beam
        default: 3
        }
        let contentH = H - 2 * frameInset
        let contentRect0 = CGRect(x: 0, y: frameInset, width: 0, height: contentH)

        // Measure every segment.
        var placed: [Placed] = []
        for seg in design.segments {
            if let p = place(seg, height: contentH, settings: settings, now: now, warnings: &warnings) {
                placed.append(p)
            }
        }
        let spacing = mm(design.segmentSpacingMM)
        let contentW = placed.reduce(0) { $0 + $1.width } + spacing * Double(max(0, placed.count - 1))
        let margin = mm(design.marginMM)
        let pictures = FramePictures(design.frame, tapeHeight: H)
        if design.frame.endPictures != nil && pictures == nil {
            warnings.append("This Mac doesn’t have the pictures for the \(design.frame.title) frame, so it prints as lines only.")
        }
        // Room between each end of the frame and the content.
        let hInset: Double = switch design.frame {
        case .none: 0
        case .pill: frameInset + contentH / 2
        case .pointed: pointDepth(H) + 2
        case .edged: edgeDepth + 4   // more than the others, or the zigzag's points touch the first letter
        default: frameInset + 2
        }
        // Room at the start and at the end. Pictures differ in width, so each end gets its own.
        let insets = pictures.map { (start: $0.startWidth + 6, end: $0.endWidth + 6) } ?? (start: hInset, end: hInset)

        var total: Double
        switch design.lengthMode {
        case .auto:
            total = contentW + insets.start + insets.end + 2 * margin
        case .fixed:
            total = mm(design.fixedLengthMM)
            if contentW + insets.start + insets.end + 2 * margin > total + 0.5 {
                warnings.append("Content is longer than the fixed label length and will be cut off.")
            }
        }
        total = max(total, mm(5))

        let columns = max(1, Int((total * k).rounded(.up)))
        let rows = settings.printableRows
        let maxColumns = 8000
        if columns > maxColumns { warnings.append("Label is very long (\(columns) columns); the printer may reject it.") }

        guard let ctx = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return RenderResult(bitmap: LabelBitmap(width: 1, height: rows), warnings: ["Render failed"], lengthMM: 0)
        }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: columns, height: rows))
        ctx.scaleBy(x: k, y: 1)

        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        defer { NSGraphicsContext.restoreGraphicsState() }

        // Frame
        let frameRect = CGRect(x: margin, y: 0, width: total - 2 * margin, height: H)
        drawFrame(design.frame, in: frameRect, pictures: pictures, ctx: ctx)

        // Content start x
        let innerX = frameRect.minX + insets.start
        let innerW = frameRect.width - insets.start - insets.end
        var x: Double = switch design.contentAlignment {
        case .leading: innerX
        case .center: innerX + (innerW - contentW) / 2
        case .trailing: innerX + innerW - contentW
        }

        /// A rect in logical units as bitmap columns.
        func toColumns(_ r: CGRect) -> CGRect { CGRect(x: r.minX * k, y: r.minY, width: r.width * k, height: r.height) }

        var spans: [ElementColumns] = []
        var ditherRects: [CGRect] = []   // in columns, y-up
        var emojiColumns: [CGRect] = []   // emoji, in columns: darkened before dithering
        var invertRects: [CGRect] = []
        var thresholdRects: [(CGRect, Double)] = []
        ctx.saveGState()
        ctx.clip(to: CGRect(x: frameRect.minX + (design.frame == .none ? 0 : 1), y: 0,
                            width: frameRect.width - (design.frame == .none ? 0 : 2), height: H))
        for p in placed {
            let r = CGRect(x: x, y: contentRect0.minY, width: p.width, height: contentH)
            p.draw(ctx, r)
            let colRect = toColumns(r)
            let emoji = p.emoji(r).map(toColumns)
            ditherRects += emoji
            emojiColumns += emoji
            let lo = min(max(0, Int(colRect.minX.rounded())), columns)
            let hi = min(max(lo, Int(colRect.maxX.rounded())), columns)
            spans.append(ElementColumns(id: p.segment.id, columns: lo..<hi))
            if p.segment.type == .image {
                if p.segment.dither { ditherRects.append(colRect) } else { thresholdRects.append((colRect, p.segment.threshold)) }
            }
            if p.segment.inverted { invertRects.append(colRect.insetBy(dx: -k, dy: 0)) }
            x += p.width + spacing
        }
        ctx.restoreGState()

        // Quantize to 1 bit.
        guard let data = ctx.data else {
            return RenderResult(bitmap: LabelBitmap(width: 1, height: rows), warnings: ["Render failed"], lengthMM: 0)
        }
        let gray = data.bindMemory(to: UInt8.self, capacity: columns * rows)
        var lum = [Double](repeating: 1, count: columns * rows)
        for i in 0..<(columns * rows) { lum[i] = Double(gray[i]) / 255 }

        // Memory row 0 is the top of the image (highest y in drawing coordinates).
        func contains(_ rects: [CGRect], col: Int, row: Int) -> Bool {
            let py = Double(rows - 1 - row) + 0.5
            let px = Double(col) + 0.5
            return rects.contains { $0.contains(CGPoint(x: px, y: py)) }
        }

        /// Changes the brightness of every pixel inside `rects`.
        func adjust(_ rects: [CGRect], _ change: (Double) -> Double) {
            guard !rects.isEmpty else { return }
            for row in 0..<rows {
                for col in 0..<columns where contains(rects, col: col, row: row) {
                    lum[row * columns + col] = change(lum[row * columns + col])
                }
            }
        }
        // Emoji are mostly pale colours; darken them so their shapes still show once dithered.
        // White stays white, so the tape round them stays blank.
        adjust(emojiColumns) { pow($0, 2.2) }
        adjust(invertRects) { 1 - $0 }

        var bitmap = LabelBitmap(width: columns, height: rows)
        // Floyd–Steinberg inside image regions, plain threshold elsewhere.
        var mask = [Bool](repeating: false, count: columns * rows)
        if !ditherRects.isEmpty {
            for row in 0..<rows { for col in 0..<columns { mask[row * columns + col] = contains(ditherRects, col: col, row: row) } }
        }
        for row in 0..<rows {
            for col in 0..<columns {
                let i = row * columns + col
                let old = lum[i]
                var cut = 0.5
                if !thresholdRects.isEmpty {
                    let pt = CGPoint(x: Double(col) + 0.5, y: Double(rows - 1 - row) + 0.5)
                    if let t = thresholdRects.first(where: { $0.0.contains(pt) }) { cut = t.1 }
                }
                let black = old < cut
                bitmap[col, row] = black
                guard mask[i] else { continue }
                let err = old - (black ? 0 : 1)
                func spread(_ dx: Int, _ dy: Int, _ f: Double) {
                    let c = col + dx, r = row + dy
                    guard c >= 0, c < columns, r < rows, mask[r * columns + c] else { return }
                    lum[r * columns + c] += err * f
                }
                spread(1, 0, 7.0 / 16); spread(-1, 1, 3.0 / 16); spread(0, 1, 5.0 / 16); spread(1, 1, 1.0 / 16)
            }
        }

        if design.invert { bitmap.pixels = bitmap.pixels.map { !$0 } }
        if design.mirror {
            var m = bitmap
            for row in 0..<rows { for col in 0..<columns { m[col, row] = bitmap[columns - 1 - col, row] } }
            bitmap = m
            spans = spans.reversed().map { ElementColumns(id: $0.id, columns: (columns - $0.columns.upperBound)..<(columns - $0.columns.lowerBound)) }
        }

        return RenderResult(bitmap: bitmap, warnings: warnings, lengthMM: Double(columns) / settings.columnsPerMM,
                            elementColumns: spans)
    }

    // MARK: - Segments

    private static func place(_ seg: Segment, height h: Double, settings: RenderSettings, now: Date, warnings: inout [String]) -> Placed? {
        let k = settings.stretch
        switch seg.type {
        case .text, .date:
            var string = seg.text
            if seg.type == .date {
                let f = DateFormatter()
                f.dateFormat = seg.dateFormat
                string = f.string(from: now.addingTimeInterval(Double(seg.dateOffsetDays) * 86_400))
            }
            guard !string.isEmpty else { return nil }
            let lines = string.components(separatedBy: "\n")
            if lines.count > 3 { warnings.append("More than 3 lines of text will be very small.") }
            if seg.isVertical { return placeVertical(seg, lines: lines, height: h, settings: settings, warnings: &warnings) }
            let pointSize = seg.fontSize > 0 ? seg.fontSize : autoSize(seg, lineCount: lines.count, height: h)
            let attr = attributed(string, seg: seg, size: pointSize)
            let measured = attr.boundingRect(with: CGSize(width: 100_000, height: 100_000), options: [.usesLineFragmentOrigin]).size
            let textSize = CGSize(width: ceil(measured.width), height: measured.height)
            let room = StyleRoom(seg, size: pointSize)
            warnIfTooSmallForStyle(seg, size: pointSize, settings: settings, warnings: &warnings)
            let size = CGSize(width: textSize.width + room.total, height: textSize.height + room.total)
            let draw = { (r: CGRect) in
                drawStyled(attr, in: room.letters(in: r, size: textSize), seg: seg, size: pointSize)
            }
            if size.height > h + 0.5 && inkOutsideBand(size: size, height: h, draw: draw) {
                warnings.append("Text “\(lines[0])” is taller than the tape and will be clipped.")
            }
            let emoji = emojiFrames(in: attr, size: CGSize(width: ceil(text.width), height: text.height))
            return Placed(segment: seg, width: size.width, draw: { _, r in
                draw(CGRect(x: r.minX, y: r.midY - size.height / 2, width: size.width, height: size.height))
            }, emoji: { r in
                // The letters sit at the top left of the box, above the shadow.
                emoji.map { $0.offsetBy(dx: r.minX, dy: r.midY - size.height / 2 + pad) }
            })

        case .symbol:
            guard let cg = symbolImage(seg.symbolName, bold: seg.bold) else {
                warnings.append("Unknown symbol “\(seg.symbolName)”.")
                return nil
            }
            let sh = h
            let w = Double(cg.width) / Double(cg.height) * sh
            return Placed(segment: seg, width: w) { ctx, r in
                ctx.interpolationQuality = .high
                ctx.draw(cg, in: CGRect(x: r.minX, y: r.midY - sh / 2, width: w, height: sh))
            }

        case .qrCode:
            let f = CIFilter.qrCodeGenerator()
            f.message = Data(seg.payload.utf8)
            f.correctionLevel = "L"
            guard let cg = ciImage(f.outputImage) else { return nil }
            let n = Double(cg.width)
            var module = floor(h / n)
            if module < 1 {
                warnings.append("QR code has too much data for 12 mm tape (\(Int(n)) modules, max \(Int(h))). Shorten it, or it won't scan.")
                module = h / n
            }
            let side = module * n
            return Placed(segment: seg, width: side) { ctx, r in
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: CGRect(x: r.minX, y: r.midY - side / 2, width: side, height: side))
            }

        case .barcode:
            let f = CIFilter.code128BarcodeGenerator()
            f.message = Data(seg.payload.utf8)
            f.quietSpace = 0
            f.barcodeHeight = 1
            guard let cg = ciImage(f.outputImage) else {
                warnings.append("Barcode text must be plain ASCII.")
                return nil
            }
            let w = Double(cg.width * max(1, seg.moduleWidth)) / k
            return Placed(segment: seg, width: w) { ctx, r in
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: CGRect(x: r.minX, y: r.minY, width: w, height: r.height))
            }

        case .image:
            guard let data = seg.imageData, let img = NSImage(data: data),
                  let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                warnings.append("Image segment has no image.")
                return nil
            }
            let aspect = Double(cg.width) / Double(max(1, cg.height))
            let w = h * aspect
            return Placed(segment: seg, width: w) { ctx, r in
                ctx.saveGState()
                ctx.interpolationQuality = .high
                ctx.setFillColor(gray: 1, alpha: 1)   // flatten transparency onto white
                ctx.fill(r)
                ctx.draw(cg, in: r)
                ctx.restoreGState()
            }

        case .spacer:
            return Placed(segment: seg, width: seg.widthMM * settings.columnsPerMM / k) { _, _ in }
        }
    }

    // MARK: - Text

    private static func font(_ seg: Segment, size: Double) -> NSFont {
        var traits: NSFontTraitMask = []
        if seg.bold { traits.insert(.boldFontMask) }
        if seg.italic { traits.insert(.italicFontMask) }
        let fm = NSFontManager.shared
        var f = fm.font(withFamily: seg.fontFamily, traits: traits, weight: 5, size: size)
            ?? NSFont.systemFont(ofSize: size, weight: seg.bold ? .bold : .regular)
        if seg.bold && !fm.traits(of: f).contains(.boldFontMask) { f = fm.convert(f, toHaveTrait: .boldFontMask) }
        if seg.italic && !fm.traits(of: f).contains(.italicFontMask) { f = fm.convert(f, toHaveTrait: .italicFontMask) }
        return f
    }

    private static func lineHeight(_ f: NSFont) -> Double { ceil(f.ascender - f.descender) }

    /// The largest size for which `fits` holds, in head rows.
    private static func largestSize(where fits: (Double) -> Bool) -> Double {
        var lo = 3.0, hi = 200.0
        for _ in 0..<20 {
            let mid = (lo + hi) / 2
            if fits(mid) { lo = mid } else { hi = mid }
        }
        return lo
    }

    /// Auto size: the largest size whose lines, with room for their styles, fit the available height.
    private static func autoSize(_ seg: Segment, lineCount: Int, height: Double) -> Double {
        largestSize { size in
            lineHeight(font(seg, size: size)) * Double(lineCount) + StyleRoom(seg, size: size).total <= height
        }
    }

    /// How far the shadow falls below and to the right of the letters, in head rows.
    private static func shadowOffset(_ size: Double) -> Double { max(2, size * 0.14) }

    /// The width of the outline round hollow letters, in head rows. It's centred on the letters' edges.
    private static func outlineWidth(_ size: Double) -> Double { max(1.2, size * 0.07) }

    /// Below this size, in head rows, outlined letters fill in and a shadow runs into the letters.
    static let smallestStyledSize = 16.0

    private static func warnIfTooSmallForStyle(_ seg: Segment, size: Double, settings: RenderSettings, warnings: inout [String]) {
        guard seg.isOutline || seg.isShadow, size < smallestStyledSize else { return }
        let style = seg.isOutline ? "Outline" : "Shadow"
        let points = Int(settings.points(fromDots: smallestStyledSize).rounded(.up))
        warnings.append("\(style) text smaller than \(points) pt may not print clearly.")
    }

    /// The extra room Outline and Shadow need round the letters, in head rows.
    private struct StyleRoom {
        /// The shadow, below and to the right.
        var shadow = 0.0
        /// The outer half of the outline, on every side.
        var edge = 0.0

        init(_ seg: Segment, size: Double) {
            if seg.isShadow { shadow = shadowOffset(size) }
            if seg.isOutline { edge = outlineWidth(size) / 2 }
        }

        var total: Double { shadow + 2 * edge }

        /// Where letters of `size` go in a `box` that is `total` larger: at its top left, clear of the edge.
        func letters(in box: CGRect, size: CGSize) -> CGRect {
            CGRect(x: box.minX + edge, y: box.maxY - edge - size.height, width: size.width, height: size.height)
        }
    }

    /// Draws text of font `size` with the Element's Outline and Shadow styles. Plain text is drawn as it is.
    private static func drawStyled(_ attr: NSAttributedString, in rect: CGRect, seg: Segment, size: Double) {
        // Stroke widths are a percentage of the font size; these are in head rows.
        func percent(_ dots: Double) -> Double { dots / size * 100 }
        func restyled(_ extra: [NSAttributedString.Key: Any]) -> NSAttributedString {
            let m = NSMutableAttributedString(attributedString: attr)
            m.addAttributes(extra, range: NSRange(location: 0, length: m.length))
            return m
        }
        func draw(_ a: NSAttributedString, _ r: CGRect) { a.draw(with: r, options: [.usesLineFragmentOrigin]) }

        if seg.isShadow {
            let d = shadowOffset(size)
            draw(attr, rect.offsetBy(dx: d, dy: -d))
            // A white edge round the letters keeps the shadow from merging into them.
            let gap = max(0.75, size * 0.035)
            draw(restyled([.foregroundColor: NSColor.white, .strokeColor: NSColor.white, .strokeWidth: percent(2 * gap)]), rect)
        }
        if seg.isOutline {
            // Blank out the inside first, so a shadow doesn't show through the hollow letters.
            draw(restyled([.foregroundColor: NSColor.white]), rect)
            draw(restyled([.strokeColor: NSColor.black, .strokeWidth: percent(outlineWidth(size))]), rect)
        } else {
            draw(attr, rect)
        }
    }

    /// Lays out vertical text: each letter turned a quarter turn anticlockwise and placed one after another along the tape,
    /// so it reads top to bottom when the label hangs with its start at the top. Lines sit side by side across the tape,
    /// the first at the bottom edge (on the left once the label hangs).
    private static func placeVertical(_ seg: Segment, lines: [String], height h: Double, settings: RenderSettings,
                                      warnings: inout [String]) -> Placed? {
        let letters = lines.map { $0.map(String.init) }
        let longest = letters.map(\.count).max() ?? 0
        guard longest > 0 else { return nil }
        var plain = seg
        plain.letterSpacing = 0   // Letter spacing goes between letters along the tape, below.
        // A line under or through each turned letter would cross the text, not follow it.
        plain.underline = false
        plain.strikethrough = false
        let n = Double(lines.count)
        // A turned letter's width runs across the tape.
        func widest(_ size: Double) -> Double {
            letters.joined().map { attributed($0, seg: plain, size: size).size().width }.max() ?? 0
        }
        func room(_ size: Double) -> Double { StyleRoom(seg, size: size).total }

        let size: Double
        if seg.fontSize > 0 {
            size = seg.fontSize
            if (widest(size) + room(size)) * n > h + 0.5 {
                warnings.append("Vertical text “\(lines[0])” is too big for the tape and will be clipped.")
            }
        } else {
            size = largestSize { (widest($0) + room($0)) * n <= h }
        }
        warnIfTooSmallForStyle(seg, size: size, settings: settings, warnings: &warnings)
        let styleRoom = StyleRoom(seg, size: size)
        let column = widest(size) + styleRoom.total
        let pitch = lineHeight(font(seg, size: size)) + styleRoom.total + seg.letterSpacing
        let length = Double(longest) * pitch - seg.letterSpacing

        return Placed(segment: seg, width: max(1, length)) { ctx, r in
            let bottom = r.midY - n * column / 2
            for (i, line) in letters.enumerated() {
                let spare = Double(longest - line.count) * pitch
                let start = switch seg.alignment { case .leading: 0.0; case .center: spare / 2; case .trailing: spare }
                for (j, letter) in line.enumerated() {
                    let attr = attributed(letter, seg: plain, size: size)
                    let s = attr.size()
                    let box = CGRect(x: -(s.width + styleRoom.total) / 2, y: -(s.height + styleRoom.total) / 2,
                                     width: s.width + styleRoom.total, height: s.height + styleRoom.total)
                    ctx.saveGState()
                    // Logical units are square on the tape, so turning here turns the letter on paper.
                    ctx.translateBy(x: r.minX + start + Double(j) * pitch + (pitch - seg.letterSpacing) / 2,
                                    y: bottom + (Double(i) + 0.5) * column)
                    ctx.rotate(by: .pi / 2)
                    drawStyled(attr, in: styleRoom.letters(in: box, size: s), seg: seg, size: size)
                    ctx.restoreGState()
                }
            }
        }
    }

    private static func attributed(_ s: String, seg: Segment, size: Double) -> NSAttributedString {
        let f = font(seg, size: size)
        let para = NSMutableParagraphStyle()
        para.minimumLineHeight = lineHeight(f)
        para.maximumLineHeight = lineHeight(f)
        para.alignment = switch seg.alignment { case .leading: .left; case .center: .center; case .trailing: .right }
        var attrs: [NSAttributedString.Key: Any] = [
            .font: f, .foregroundColor: NSColor.black, .paragraphStyle: para, .kern: seg.letterSpacing,
        ]
        if seg.underline { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if seg.strikethrough { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return NSAttributedString(string: s, attributes: attrs)
    }

    /// Where the colour emoji in `attr` fall when it's drawn into a box of `size`, measured from the box's bottom left.
    private static func emojiFrames(in attr: NSAttributedString, size: CGSize) -> [CGRect] {
        let string = attr.string
        let font = attr.attribute(.font, at: 0, effectiveRange: nil) as? NSFont ?? .systemFont(ofSize: 12)
        let ranges = string.indices.filter { string[$0].printsAsColourEmoji(fallingBackFrom: font) }
            .map { NSRange($0...$0, in: string) }
        guard !ranges.isEmpty else { return [] }
        let storage = NSTextStorage(attributedString: attr)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: CGSize(width: size.width, height: 100_000))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        return ranges.map { range in
            let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let r = layout.boundingRect(forGlyphRange: glyphs, in: container)   // y down from the top
            return CGRect(x: r.minX, y: size.height - r.maxY, width: r.width, height: r.height)
        }
    }

    /// Whether text `draw` puts in a box of `size`, centred on a band `height` tall as on the tape, has ink outside it.
    /// The line height includes room for accents and descenders that many words don't use, so it overstates clipping.
    private static func inkOutsideBand(size: CGSize, height: Double, draw: (CGRect) -> Void) -> Bool {
        let pad = ceil(size.height)
        let w = Int(ceil(size.width)) + 2, rows = Int(ceil(height + 2 * pad))
        guard w > 0, rows > 0, let ctx = CGContext(data: nil, width: w, height: rows, bitsPerComponent: 8, bytesPerRow: w,
                                                   space: CGColorSpaceCreateDeviceGray(),
                                                   bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return true }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: rows))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let y = pad + height / 2 - size.height / 2
        draw(CGRect(x: 1, y: y, width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = ctx.data?.bindMemory(to: UInt8.self, capacity: w * rows) else { return true }
        // Memory row 0 is the top. Rows wholly outside [pad, pad + height) in drawing coordinates are off the tape.
        for row in 0..<rows {
            let bottom = Double(rows - 1 - row)
            guard bottom + 1 <= pad || bottom >= pad + height else { continue }
            for col in 0..<w where data[row * w + col] < 128 { return true }
        }
        return false
    }

    /// Draws an image into a bitmap. With `inBlack`, everything drawn becomes black, keeping its transparency.
    private static func rasterize(_ img: NSImage, inBlack: Bool = false) -> CGImage? {
        let size = img.size
        let w = Int(size.width.rounded(.up)), h = Int(size.height.rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                                space: CGColorSpaceCreateDeviceRGB(),
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        img.draw(in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        if inBlack {
            ctx.setBlendMode(.sourceIn)
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        return ctx.makeImage()
    }

    /// An SF Symbol drawn in black on a transparent background, large enough to scale down cleanly.
    private static func symbolImage(_ name: String, bold: Bool = false) -> CGImage? {
        // Rasterize large, then let CoreGraphics scale down (NSImage symbol drawing is unreliable in offscreen contexts).
        // Monochrome keeps cut-outs (the check in "checkmark.circle.fill") transparent, so they print as blank tape.
        // A palette colour would paint every layer, cut-outs included, black.
        let config = NSImage.SymbolConfiguration(pointSize: 128, weight: bold ? .bold : .regular)
            .applying(.preferringMonochrome())
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            .flatMap { rasterize($0, inBlack: true) }
    }

    private static func ciImage(_ image: CIImage?) -> CGImage? {
        guard let image else { return nil }
        return CIContext(options: [.useSoftwareRenderer: true]).createCGImage(image, from: image.extent)
    }

    // MARK: - Frames

    /// How far the ends of a Pointed frame reach out beside the content, for a tape `height` head rows tall.
    private static func pointDepth(_ height: Double) -> Double { (height * 0.3).rounded() }

    /// How deep the zigzag at the ends of an Edged frame is, in head rows.
    private static let edgeDepth = 4.0

    /// How many points the zigzag at each end of an Edged frame has.
    private static let edgeTeeth = 4

    /// The pictures at the ends of a picture frame, drawn ready to scale onto the tape.
    private struct FramePictures {
        var start: CGImage
        var end: CGImage
        /// Whether the end picture is turned to face the other way, as a mirror image of the start.
        var mirrorEnd: Bool
        var startHeight: Double
        var endHeight: Double
        var startWidth: Double { Double(start.width) / Double(start.height) * startHeight }
        var endWidth: Double { Double(end.width) / Double(end.height) * endHeight }

        /// Nil for a frame without pictures, or if this Mac lacks the symbols.
        init?(_ style: FrameStyle, tapeHeight: Double) {
            guard let pictures = style.endPictures,
                  let start = Self.image(pictures.start), let end = Self.image(pictures.end) else { return nil }
            self.start = start
            self.end = end
            mirrorEnd = pictures.mirrorEnd
            // Symbols stop a row short of the tape at top and bottom, so they sit between the frame's lines.
            startHeight = pictures.start.fillsTape ? tapeHeight : tapeHeight - 2
            endHeight = pictures.end.fillsTape ? tapeHeight : tapeHeight - 2
        }

        private static func image(_ picture: FramePicture) -> CGImage? {
            switch picture {
            case .symbol(let name): symbolImage(name)
            case .alligatorHead: FrameArt.alligatorHead()
            case .alligatorTail: FrameArt.alligatorTail()
            case .steamEngine: FrameArt.steamEngine()
            case .caboose: FrameArt.caboose()
            case .monorailCab: FrameArt.monorailCab()
            }
        }
    }

    private static func drawFrame(_ style: FrameStyle, in r: CGRect, pictures: FramePictures?, ctx: CGContext) {
        guard style != .none else { return }
        ctx.saveGState()
        ctx.setStrokeColor(gray: 0, alpha: 1)
        ctx.setLineWidth(1)
        let inner = r.insetBy(dx: 0.5, dy: 0.5)
        switch style {
        case .none: break
        case .box:
            ctx.stroke(inner)
        case .rounded:
            ctx.addPath(CGPath(roundedRect: inner, cornerWidth: 5, cornerHeight: 5, transform: nil)); ctx.strokePath()
        case .pill:
            let rad = inner.height / 2
            ctx.addPath(CGPath(roundedRect: inner, cornerWidth: rad, cornerHeight: rad, transform: nil)); ctx.strokePath()
        case .double:
            ctx.stroke(inner)
            ctx.stroke(inner.insetBy(dx: 2, dy: 2))
        case .dashed:
            ctx.setLineDash(phase: 0, lengths: [3, 2])
            ctx.stroke(inner)
        case .brackets:
            let t = min(6, inner.width / 4)
            for (x, dir) in [(inner.minX, 1.0), (inner.maxX, -1.0)] {
                ctx.move(to: CGPoint(x: x + t * dir, y: inner.maxY))
                ctx.addLine(to: CGPoint(x: x, y: inner.maxY))
                ctx.addLine(to: CGPoint(x: x, y: inner.minY))
                ctx.addLine(to: CGPoint(x: x + t * dir, y: inner.minY))
            }
            ctx.strokePath()
        case .pointed:
            let d = pointDepth(r.height)   // as in the layout, so the content keeps clear of the points
            ctx.move(to: CGPoint(x: inner.minX + d, y: inner.maxY))
            ctx.addLine(to: CGPoint(x: inner.maxX - d, y: inner.maxY))
            ctx.addLine(to: CGPoint(x: inner.maxX, y: inner.midY))
            ctx.addLine(to: CGPoint(x: inner.maxX - d, y: inner.minY))
            ctx.addLine(to: CGPoint(x: inner.minX + d, y: inner.minY))
            ctx.addLine(to: CGPoint(x: inner.minX, y: inner.midY))
            ctx.closePath()
            ctx.strokePath()
        case .edged:
            // Lines along the top and bottom, joined at each end by a zigzag.
            let t = edgeDepth, teeth = edgeTeeth
            for (x, dir) in [(inner.minX, 1.0), (inner.maxX, -1.0)] {
                ctx.move(to: CGPoint(x: x + t * dir, y: inner.maxY))
                for i in 1...(2 * teeth) {
                    let y = inner.maxY - inner.height * Double(i) / Double(2 * teeth)
                    ctx.addLine(to: CGPoint(x: i.isMultiple(of: 2) ? x + t * dir : x, y: y))
                }
            }
            ctx.move(to: CGPoint(x: inner.minX + t, y: inner.maxY)); ctx.addLine(to: CGPoint(x: inner.maxX - t, y: inner.maxY))
            ctx.move(to: CGPoint(x: inner.minX + t, y: inner.minY)); ctx.addLine(to: CGPoint(x: inner.maxX - t, y: inner.minY))
            ctx.strokePath()
        case .train, .monorail, .hearts, .flowers, .alligator:
            guard let p = pictures else { break }
            switch style.track {
            case nil:
                // Lines along the top and bottom from one picture to the other.
                ctx.move(to: CGPoint(x: r.minX + p.startWidth, y: inner.maxY))
                ctx.addLine(to: CGPoint(x: r.maxX - p.endWidth, y: inner.maxY))
                ctx.move(to: CGPoint(x: r.minX + p.startWidth, y: inner.minY))
                ctx.addLine(to: CGPoint(x: r.maxX - p.endWidth, y: inner.minY))
                ctx.strokePath()
            case .rail:
                // A rail under the pictures as well.
                ctx.move(to: CGPoint(x: r.minX, y: inner.minY))
                ctx.addLine(to: CGPoint(x: r.maxX, y: inner.minY))
                ctx.strokePath()
            case .beam?:
                ctx.setFillColor(gray: 0, alpha: 1)
                ctx.fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * FrameTrack.beam.thickness))
            }
            ctx.interpolationQuality = .high
            ctx.draw(p.start, in: CGRect(x: r.minX, y: r.midY - p.startHeight / 2, width: p.startWidth, height: p.startHeight))
            let end = CGRect(x: r.maxX - p.endWidth, y: r.midY - p.endHeight / 2, width: p.endWidth, height: p.endHeight)
            if p.mirrorEnd {
                ctx.translateBy(x: end.maxX + end.minX, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            ctx.draw(p.end, in: end)
        }
        ctx.restoreGState()
    }
}

public extension LabelRenderer {
    /// A calibration print: an up arrow and "TOP" inside a box frame, so orientation, mirroring and clipped rows are easy to spot.
    static func testPattern(settings: RenderSettings) -> LabelBitmap {
        var d = LabelDesign(name: "Test", segments: [.symbol("arrow.up"), .text("TOP  ABC 123", bold: true), .symbol("arrow.right")])
        d.marginMM = 2
        d.frame = .box
        return render(d, settings: settings).bitmap
    }
}

/// TapeLabel's own pictures for the Alligator and Train frames, drawn as shapes so they scale to any tape.
/// Coordinates are in tape heights, y up.
enum FrameArt {
    /// The alligator's head, facing left with its jaws open. Its back and belly meet the frame's lines on the right.
    static func alligatorHead() -> CGImage? {
        draw(width: 1.5) { ctx in
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 1.5, y: 1))
            p.addLine(to: CGPoint(x: 1.1, y: 1))
            p.addQuadCurve(to: CGPoint(x: 0.25, y: 0.84), control: CGPoint(x: 0.7, y: 0.99))   // skull to snout
            p.addQuadCurve(to: CGPoint(x: 0.02, y: 0.76), control: CGPoint(x: 0.08, y: 0.92))  // nostril bump
            p.addQuadCurve(to: CGPoint(x: 0.1, y: 0.62), control: CGPoint(x: 0, y: 0.64))
            teeth(p, to: CGPoint(x: 1.05, y: 0.58), count: 6, depth: -0.08)                    // upper teeth point down
            p.addLine(to: CGPoint(x: 1.22, y: 0.45))                                           // the hinge of the jaw
            p.addLine(to: CGPoint(x: 1.05, y: 0.32))
            teeth(p, to: CGPoint(x: 0.25, y: 0.28), count: 5, depth: 0.08)                     // lower teeth point up
            p.addQuadCurve(to: CGPoint(x: 0.35, y: 0.06), control: CGPoint(x: 0.14, y: 0.2))   // chin
            p.addQuadCurve(to: CGPoint(x: 1.0, y: 0), control: CGPoint(x: 0.55, y: 0))
            p.addLine(to: CGPoint(x: 1.5, y: 0))
            // The back of the head curves in, so only the back and belly join the frame's lines.
            p.addLine(to: CGPoint(x: 1.5, y: 0.06))
            p.addQuadCurve(to: CGPoint(x: 1.5, y: 0.94), control: CGPoint(x: 1.05, y: 0.5))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
            // The eye: a hole with a pupil in it.
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: 0.9, y: 0.7, width: 0.22, height: 0.22))
            ctx.setBlendMode(.normal)
            ctx.fillEllipse(in: CGRect(x: 0.98, y: 0.76, width: 0.1, height: 0.1))
        }
    }

    /// The alligator's tail, tapering to a point on the right with a ridge of spikes along its top.
    static func alligatorTail() -> CGImage? {
        draw(width: 1.8) { ctx in
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: 1))
            p.addLine(to: CGPoint(x: 0.1, y: 0.88))
            teeth(p, to: CGPoint(x: 1.5, y: 0.62), count: 6, depth: 0.1)                       // the ridge
            p.addQuadCurve(to: CGPoint(x: 1.8, y: 0.56), control: CGPoint(x: 1.68, y: 0.62))   // the tip
            p.addQuadCurve(to: CGPoint(x: 0.6, y: 0.26), control: CGPoint(x: 1.3, y: 0.36))
            p.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: 0.22, y: 0.1))
            // The start of the tail curves in, so only the back and belly join the frame's lines.
            p.addLine(to: CGPoint(x: 0, y: 0.06))
            p.addQuadCurve(to: CGPoint(x: 0, y: 0.94), control: CGPoint(x: 0.4, y: 0.5))
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
        }
    }

    /// A steam engine facing left: cowcatcher, smokestack, boiler, cab and wheels, standing on the track (the frame's bottom line).
    static func steamEngine() -> CGImage? {
        draw(width: 1.9) { ctx in
            // Cowcatcher, then the boiler with its smokestack and steam dome.
            let front = CGMutablePath()
            front.move(to: CGPoint(x: 0.04, y: 0.08))
            front.addLine(to: CGPoint(x: 0.34, y: 0.08))
            front.addLine(to: CGPoint(x: 0.34, y: 0.42))
            front.closeSubpath()
            ctx.addPath(front)
            ctx.fillPath()
            ctx.fill(CGRect(x: 0.3, y: 0.38, width: 1.05, height: 0.32))                          // boiler
            ctx.fill(CGRect(x: 0.24, y: 0.42, width: 0.08, height: 0.24))                          // boiler front
            let stack = CGMutablePath()
            stack.move(to: CGPoint(x: 0.48, y: 0.7))
            stack.addLine(to: CGPoint(x: 0.6, y: 0.7))
            stack.addLine(to: CGPoint(x: 0.68, y: 0.97))
            stack.addLine(to: CGPoint(x: 0.4, y: 0.97))
            stack.closeSubpath()
            ctx.addPath(stack)                                                                    // smokestack, flared at the top
            ctx.fillPath()
            ctx.fillEllipse(in: CGRect(x: 0.82, y: 0.62, width: 0.2, height: 0.18))               // steam dome
            ctx.fill(CGRect(x: 0.1, y: 0.3, width: 1.78, height: 0.08))                           // running board
            // The cab, with a window and an overhanging roof.
            ctx.fill(CGRect(x: 1.35, y: 0.38, width: 0.53, height: 0.54))
            ctx.fill(CGRect(x: 1.28, y: 0.9, width: 0.62, height: 0.1))
            ctx.setBlendMode(.clear)
            ctx.fill(CGRect(x: 1.48, y: 0.56, width: 0.26, height: 0.24))
            ctx.setBlendMode(.normal)
            // Wheels: a small leading wheel and two big drivers, joined by a rod.
            wheel(ctx, x: 0.52, radius: 0.12)
            wheel(ctx, x: 1.05, radius: 0.2)
            wheel(ctx, x: 1.55, radius: 0.2)
            ctx.fill(CGRect(x: 1.0, y: 0.19, width: 0.6, height: 0.06))
        }
    }

    /// A caboose: a car with a cupola on its roof and a wheel at each end, standing on the track.
    static func caboose() -> CGImage? {
        draw(width: 1.5) { ctx in
            ctx.fill(CGRect(x: 0, y: 0.2, width: 0.12, height: 0.06))                             // coupling
            ctx.fill(CGRect(x: 0.1, y: 0.26, width: 1.3, height: 0.5))                            // body
            ctx.fill(CGRect(x: 0.04, y: 0.74, width: 1.42, height: 0.07))                         // roof
            ctx.fill(CGRect(x: 0.5, y: 0.8, width: 0.5, height: 0.14))                            // cupola
            ctx.fill(CGRect(x: 0.45, y: 0.93, width: 0.6, height: 0.07))                          // cupola roof
            ctx.setBlendMode(.clear)
            for x in [0.25, 0.65, 1.05] { ctx.fill(CGRect(x: x, y: 0.44, width: 0.2, height: 0.2)) }   // windows
            ctx.setBlendMode(.normal)
            wheel(ctx, x: 0.38, radius: 0.13)
            wheel(ctx, x: 1.12, radius: 0.13)
        }
    }

    /// A streamlined monorail cab facing left: a sloping nose with a wide windshield, a stripe along its side,
    /// round-cornered windows and a skirt that wraps the beam it rides on (the frame's beam).
    static func monorailCab() -> CGImage? {
        draw(width: 1.8) { ctx in
            let body = CGMutablePath()
            body.move(to: CGPoint(x: 1.8, y: 0.88))
            body.addLine(to: CGPoint(x: 0.75, y: 0.88))
            body.addQuadCurve(to: CGPoint(x: 0.02, y: 0.34), control: CGPoint(x: 0.12, y: 0.86))   // the sloping nose
            body.addQuadCurve(to: CGPoint(x: 0.34, y: 0.06), control: CGPoint(x: 0, y: 0.08))
            body.addLine(to: CGPoint(x: 1.8, y: 0.06))
            body.closeSubpath()
            ctx.addPath(body)
            ctx.fillPath()
            ctx.fill(CGRect(x: 1.0, y: 0.86, width: 0.55, height: 0.1))                             // roof unit
            ctx.setBlendMode(.clear)
            // The windshield follows the nose.
            let windshield = CGMutablePath()
            windshield.move(to: CGPoint(x: 0.74, y: 0.8))
            windshield.addLine(to: CGPoint(x: 0.92, y: 0.8))
            windshield.addLine(to: CGPoint(x: 0.82, y: 0.52))
            windshield.addLine(to: CGPoint(x: 0.16, y: 0.52))
            windshield.addQuadCurve(to: CGPoint(x: 0.74, y: 0.8), control: CGPoint(x: 0.3, y: 0.8))
            ctx.addPath(windshield)
            ctx.fillPath()
            // Passenger windows, then a stripe from the nose along the side.
            for x in [1.08, 1.42] {
                ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: 0.52, width: 0.24, height: 0.28), cornerWidth: 0.06, cornerHeight: 0.06, transform: nil))
            }
            ctx.fillPath()
            ctx.fill(CGRect(x: 0.12, y: 0.36, width: 1.68, height: 0.06))
            // The gap between the skirt and the beam it wraps.
            ctx.fill(CGRect(x: 0.3, y: 0.15, width: 1.5, height: 0.04))
            ctx.setBlendMode(.normal)
        }
    }

    /// A wheel resting on the track: a black rim with a hole round its hub.
    private static func wheel(_ ctx: CGContext, x: Double, radius r: Double) {
        let c = CGPoint(x: x, y: 0.04 + r)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        ctx.setBlendMode(.clear)
        ctx.fillEllipse(in: CGRect(x: c.x - r * 0.55, y: c.y - r * 0.55, width: r * 1.1, height: r * 1.1))
        ctx.setBlendMode(.normal)
        ctx.fillEllipse(in: CGRect(x: c.x - r * 0.2, y: c.y - r * 0.2, width: r * 0.4, height: r * 0.4))
    }

    /// Adds a row of `count` triangular points from the path's current point to `end`, each `depth` high (negative points down).
    private static func teeth(_ p: CGMutablePath, to end: CGPoint, count: Int, depth: Double) {
        let start = p.currentPoint
        for i in 0..<count {
            let t0 = Double(i) / Double(count), t1 = Double(i + 1) / Double(count), tm = (t0 + t1) / 2
            func at(_ t: Double) -> CGPoint { CGPoint(x: start.x + (end.x - start.x) * t, y: start.y + (end.y - start.y) * t) }
            p.addLine(to: CGPoint(x: at(tm).x, y: at(tm).y + depth))
            p.addLine(to: at(t1))
        }
    }

    /// Draws a picture `width` tape heights wide into a large transparent image.
    private static func draw(width: Double, _ body: (CGContext) -> Void) -> CGImage? {
        let s = 256.0
        guard let ctx = CGContext(data: nil, width: Int(width * s), height: Int(s), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: s, y: s)
        ctx.setFillColor(gray: 0, alpha: 1)
        body(ctx)
        return ctx.makeImage()
    }
}

extension Character {
    /// Whether macOS draws this character in colour from the emoji font when `font` lacks it,
    /// not as a text glyph like "#" or "1". Asking the font covers symbols that only become emoji through fallback.
    func printsAsColourEmoji(fallingBackFrom font: NSFont) -> Bool {
        guard unicodeScalars.contains(where: { $0.properties.isEmoji }) else { return false }
        let s = String(self)
        let used = CTFontCreateForString(font, s as CFString, CFRange(location: 0, length: (s as NSString).length))
        return CTFontGetSymbolicTraits(used).contains(.traitColorGlyphs)
    }
}
