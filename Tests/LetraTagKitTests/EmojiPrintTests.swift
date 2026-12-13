import XCTest
@testable import LetraTagKit

/// Colour emoji in Text Elements (issue #35). A plain black-or-white cut-off loses pale colours,
/// so emoji are dithered like photos while letters stay crisp.
final class EmojiPrintTests: XCTestCase {
    private func bitmap(_ text: String, alignment: HAlign = .center) -> LabelBitmap {
        var seg = Segment.text(text)
        seg.alignment = alignment
        var design = LabelDesign(name: "", segments: [seg])
        design.contentAlignment = .leading
        return LabelRenderer.render(design).bitmap
    }

    private func ink(_ b: LabelBitmap, columns: Range<Int>? = nil) -> Int {
        let cols = columns ?? 0..<b.width
        return cols.reduce(0) { sum, c in sum + (0..<b.height).filter { b[c, $0] }.count }
    }

    func testPaleEmojiStillPrint() {
        // A pink pig is lighter than 50% grey almost everywhere, so a plain cut-off prints only its eyes and nostrils.
        for emoji in ["🐷", "🐬", "🍌", "🧀"] {
            let b = bitmap(emoji)
            XCTAssertGreaterThan(ink(b), 120, "\(emoji) should print as more than a few dots")
        }
    }

    func testLettersBesideAnEmojiStayCrisp() {
        // The letters before an emoji print exactly as they do on their own.
        let alone = bitmap("Pig", alignment: .leading)
        let withEmoji = bitmap("Pig 🐷", alignment: .leading)
        let lastInk = (0..<alone.width).last { c in (0..<alone.height).contains { alone[c, $0] } }!
        let letters = 0...lastInk
        for c in letters {
            for r in 0..<alone.height { XCTAssertEqual(withEmoji[c, r], alone[c, r], "column \(c) row \(r)") }
        }
    }
}
