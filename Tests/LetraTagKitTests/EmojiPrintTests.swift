import AppKit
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

    func testPaleEmojiStillPrintInShadowAndOutlineText() {
        // Shadow and Outline move the letters inside their box, so the emoji's dithered area must move with them.
        for style in ["shadow", "outline"] {
            var seg = Segment.text("🐷")
            if style == "shadow" { seg.shadow = true } else { seg.outline = true }
            let b = LabelRenderer.render(LabelDesign(name: "", segments: [seg])).bitmap
            XCTAssertGreaterThan(ink(b), 120, "a pig with \(style) should print as more than a few dots")
        }
    }

    func testEmojiKeepTheirShapeNotASolidBlob() {
        // Inside the emoji's outline some dots print and some don't, so features like eyes and stripes show.
        for emoji in ["🐷", "🍎"] {
            let b = bitmap(emoji)
            let cols = (0..<b.width).filter { c in (0..<b.height).contains { b[c, $0] } }
            let rows = (0..<b.height).filter { r in (0..<b.width).contains { b[$0, r] } }
            let box = cols.count * rows.count
            let share = Double(ink(b)) / Double(box)
            XCTAssertTrue((0.2...0.8).contains(share), "\(emoji) inks \(Int(share * 100))% of its box")
        }
    }

    func testSymbolsThatOnlyBecomeEmojiThroughFallbackAreFound() {
        let font = NSFont(name: "Helvetica Neue", size: 20)!
        XCTAssertTrue(Character("🐷").printsAsColourEmoji(fallingBackFrom: font))
        XCTAssertTrue(Character("☠️").printsAsColourEmoji(fallingBackFrom: font))
        XCTAssertFalse(Character("#").printsAsColourEmoji(fallingBackFrom: font))
        XCTAssertFalse(Character("1").printsAsColourEmoji(fallingBackFrom: font))
        XCTAssertFalse(Character("A").printsAsColourEmoji(fallingBackFrom: font))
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
