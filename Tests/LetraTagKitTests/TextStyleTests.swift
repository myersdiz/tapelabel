import XCTest
@testable import LetraTagKit

/// The Outline, Shadow and Vertical text styles (issue #33).
final class TextStyleTests: XCTestCase {
    private struct Ink {
        var count = 0
        var minCol = Int.max, maxCol = Int.min, minRow = Int.max, maxRow = Int.min
        var bitmap: LabelBitmap
        var warnings: [String]

        /// Ink columns in a row, or an empty array.
        func columns(inRow row: Int) -> [Int] { (0..<bitmap.width).filter { bitmap[$0, row] } }
    }

    private func render(_ text: String, dots: Double = 0, bold: Bool = false, style: (inout Segment) -> Void = { _ in }) -> Ink {
        var seg = Segment.text(text, bold: bold)
        seg.fontSize = dots
        style(&seg)
        let result = LabelRenderer.render(LabelDesign(name: "", segments: [seg]))
        var ink = Ink(bitmap: result.bitmap, warnings: result.warnings)
        for row in 0..<result.bitmap.height {
            for col in 0..<result.bitmap.width where result.bitmap[col, row] {
                ink.count += 1
                ink.minCol = min(ink.minCol, col); ink.maxCol = max(ink.maxCol, col)
                ink.minRow = min(ink.minRow, row); ink.maxRow = max(ink.maxRow, row)
            }
        }
        return ink
    }

    // MARK: Outline

    func testOutlineLeavesLettersHollow() {
        // Across the middle of the letters, each solid stroke is one run of ink; a hollow one is two edges.
        let solid = render("HOME", dots: 24, bold: true)
        let outline = render("HOME", dots: 24, bold: true) { $0.isOutline = true }
        let row = (solid.minRow + solid.maxRow) / 2 - 3
        XCTAssertGreaterThan(Double(runs(outline, row: row)), Double(runs(solid, row: row)) * 1.5)
        // Within 1%: solid letters are very slightly lighter on iOS, which brings the two totals level.
        XCTAssertLessThan(Double(outline.count), Double(solid.count) * 1.01)
    }

    private func runs(_ ink: Ink, row: Int) -> Int {
        var count = 0, last = false
        for col in 0..<ink.bitmap.width {
            let on = ink.bitmap[col, row]
            if on && !last { count += 1 }
            last = on
        }
        return count
    }

    func testOutlineKeepsTheLetterShape() {
        let solid = render("HOME", dots: 24, bold: true)
        let outline = render("HOME", dots: 24, bold: true) { $0.isOutline = true }
        XCTAssertEqual(outline.minRow, solid.minRow, accuracy: 1)
        XCTAssertEqual(outline.maxRow, solid.maxRow, accuracy: 1)
    }

    // MARK: Shadow

    func testShadowFallsBelowAndRightOfTheLetters() {
        let plain = render("HOME", dots: 20)
        let shadow = render("HOME", dots: 20) { $0.isShadow = true }
        XCTAssertGreaterThan(shadow.count, plain.count)
        XCTAssertGreaterThan(shadow.maxRow, plain.maxRow, "shadow should reach lower than the letters")
        XCTAssertGreaterThan(shadow.maxCol - shadow.minCol, plain.maxCol - plain.minCol, "shadow should reach further right")
    }

    func testShadowIsSeparatedFromTheLetters() {
        // A white gap between the letters and their shadow keeps it from reading as bold.
        let bold = render("HOME", dots: 20, bold: true)
        let shadow = render("HOME", dots: 20) { $0.isShadow = true }
        XCTAssertNotEqual(shadow.bitmap, bold.bitmap)
        let plain = render("HOME", dots: 20)
        XCTAssertLessThan(Double(shadow.count), Double(plain.count) * 2.2)
    }

    // MARK: Vertical

    func testVerticalTurnsEachLetter() {
        // An upright "I" is taller than it is wide; turned on its side it's wider than tall.
        let plain = render("I", dots: 24)
        let vertical = render("I", dots: 24) { $0.isVertical = true }
        XCTAssertGreaterThan(plain.maxRow - plain.minRow, (plain.maxCol - plain.minCol) / 2)
        XCTAssertLessThan(vertical.maxRow - vertical.minRow, (vertical.maxCol - vertical.minCol) / 2)
    }

    func testVerticalLettersReadDownTheTapeFromItsStart() {
        // Hang the label with its start at the top and each letter is upright.
        // On the flat tape, "L" is turned a quarter turn anticlockwise: its stem lies along the bottom,
        // and its foot rises from the right-hand end of the stem.
        let l = render("L", dots: 24) { $0.isVertical = true }
        let mid = (l.minCol + l.maxCol) / 2
        let bottom = l.columns(inRow: l.maxRow)
        let top = l.columns(inRow: l.minRow)
        XCTAssertGreaterThan(bottom.count, (l.maxCol - l.minCol) / 2, "the stem should run along the bottom")
        XCTAssertTrue(top.allSatisfy { $0 > mid }, "the foot should rise at the right-hand end")
    }

    func testVerticalLettersFollowOneAnotherAlongTheTape() {
        let one = render("I", dots: 20) { $0.isVertical = true }
        let three = render("III", dots: 20) { $0.isVertical = true }
        XCTAssertGreaterThan(three.maxCol - three.minCol, 2 * (one.maxCol - one.minCol))
        XCTAssertEqual(three.maxRow - three.minRow, one.maxRow - one.minRow, accuracy: 1)
    }

    func testVerticalLinesSitSideBySideWithTheFirstAtTheBottom() {
        // Line 1 is short and line 2 long, so the far end of the label only has ink in line 2's half.
        let ink = render("I\nIIII") { $0.isVertical = true }
        XCTAssertTrue(ink.warnings.isEmpty, "\(ink.warnings)")
        let farEnd = ink.maxCol - 2
        let rows = (0..<ink.bitmap.height).filter { ink.bitmap[farEnd, $0] }
        XCTAssertFalse(rows.isEmpty)
        XCTAssertTrue(rows.allSatisfy { $0 < ink.bitmap.height / 2 }, "line 2 should be in the top half: \(rows)")
    }

    func testVerticalAutoSizeFits() {
        XCTAssertTrue(render("WWW") { $0.isVertical = true }.warnings.isEmpty)
    }

    func testVerticalTooLargeWarns() {
        let ink = render("WWW", dots: 60) { $0.isVertical = true }
        XCTAssertTrue(ink.warnings.contains { $0.contains("clipped") }, "\(ink.warnings)")
    }

    func testVerticalIgnoresUnderlineAndStrikethrough() {
        let plain = render("AB") { $0.isVertical = true }
        let lined = render("AB") { $0.isVertical = true; $0.underline = true; $0.strikethrough = true }
        XCTAssertEqual(lined.bitmap, plain.bitmap)
    }

    // MARK: Small sizes

    func testSmallOutlineOrShadowWarns() {
        let small = LabelRenderer.smallestStyledSize - 2
        XCTAssertTrue(render("Hi", dots: small) { $0.isOutline = true }.warnings.contains { $0.contains("print clearly") })
        XCTAssertTrue(render("Hi", dots: small) { $0.isShadow = true }.warnings.contains { $0.contains("print clearly") })
        XCTAssertFalse(render("Hi", dots: small).warnings.contains { $0.contains("print clearly") })
        XCTAssertFalse(render("Hi") { $0.isOutline = true; $0.isShadow = true }.warnings.contains { $0.contains("print clearly") })
    }

    func testAutoSizeLeavesRoomForTheOutline() {
        // The outline is centred on the letters' edges, so auto size makes them a little smaller to keep it on the tape.
        let plain = render("Hgy")
        let outline = render("Hgy") { $0.isOutline = true }
        XCTAssertTrue(outline.warnings.isEmpty, "\(outline.warnings)")
        XCTAssertGreaterThanOrEqual(outline.minRow, plain.minRow)
        XCTAssertLessThanOrEqual(outline.maxRow, plain.maxRow)
    }

    // MARK: Saved labels

    func testStylesAreOffForLabelsSavedBeforeThem() throws {
        let json = try JSONEncoder().encode(Segment.text("Old"))
        var dict = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        for key in ["outline", "shadow", "vertical"] { dict.removeValue(forKey: key) }
        let seg = try JSONDecoder().decode(Segment.self, from: JSONSerialization.data(withJSONObject: dict))
        XCTAssertFalse(seg.isOutline)
        XCTAssertFalse(seg.isShadow)
        XCTAssertFalse(seg.isVertical)
    }

    func testStylesAreSaved() throws {
        var seg = Segment.text("New")
        seg.isOutline = true; seg.isShadow = true; seg.isVertical = true
        let back = try JSONDecoder().decode(Segment.self, from: JSONEncoder().encode(seg))
        XCTAssertTrue(back.isOutline && back.isShadow && back.isVertical)
    }
}
