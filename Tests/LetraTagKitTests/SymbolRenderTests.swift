import XCTest
@testable import LetraTagKit

/// Filled symbols have parts cut out of them, such as the check in "checkmark.circle.fill".
/// Those parts must print as blank tape, not ink.
final class SymbolRenderTests: XCTestCase {
    private func ink(_ symbol: String, bold: Bool = false) -> Int {
        var segment = Segment.symbol(symbol)
        segment.bold = bold
        let result = LabelRenderer.render(LabelDesign(name: "", segments: [segment]))
        XCTAssertFalse(result.warnings.contains { $0.contains("Unknown symbol") }, symbol)
        return result.bitmap.pixels.filter { $0 }.count
    }

    func testCheckIsCutOutOfTheCircle() {
        let circle = ink("circle.fill")
        let check = ink("checkmark.circle.fill")
        XCTAssertGreaterThan(circle, 0)
        XCTAssertLessThan(Double(check), Double(circle) * 0.97, "the check should leave blank tape inside the circle")
    }

    func testCutOutsInOtherFilledSymbols() {
        XCTAssertLessThan(Double(ink("xmark.octagon.fill")), Double(ink("octagon.fill")) * 0.9)
        XCTAssertLessThan(Double(ink("exclamationmark.triangle.fill")), Double(ink("triangle.fill")) * 0.95)
    }

    /// The ghost and jack-o'-lantern are TapeLabel's own, not SF Symbols. They print, with their faces cut out,
    /// and Bold shrinks the cut-outs so more of the tape is inked.
    func testHalloweenSymbolsPrintWithFacesCutOut() {
        for name in ["tapelabel.ghost", "tapelabel.jackolantern"] {
            let regular = ink(name), bold = ink(name, bold: true)
            XCTAssertGreaterThan(regular, 0, name)
            XCTAssertGreaterThan(bold, regular, name)
        }
    }
}
