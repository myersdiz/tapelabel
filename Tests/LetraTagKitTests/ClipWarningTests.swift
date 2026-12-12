import XCTest
@testable import LetraTagKit

/// The "taller than the tape" warning should follow the letters drawn, not the font's line height.
final class ClipWarningTests: XCTestCase {
    private func warnsClipped(_ text: String, dots: Double) -> Bool {
        var seg = Segment.text(text)
        seg.fontSize = dots
        let result = LabelRenderer.render(LabelDesign(name: "", segments: [seg]))
        return result.warnings.contains { $0.contains("clipped") }
    }

    func testLettersThatFitDoNotWarn() {
        // 40 dots (about 29 pt): the line box is taller than the 30-row tape, but "Hello" is not.
        XCTAssertFalse(warnsClipped("Hello", dots: 40))
    }

    func testDescendersThatDoNotFitWarn() {
        XCTAssertTrue(warnsClipped("Hgy", dots: 40))
    }

    func testTooLargeWarns() {
        XCTAssertTrue(warnsClipped("Hello", dots: 60))
    }

    func testAutoSizeNeverWarns() {
        XCTAssertFalse(warnsClipped("Hgy", dots: 0))
    }
}
