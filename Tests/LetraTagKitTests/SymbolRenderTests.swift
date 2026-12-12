import XCTest
@testable import LetraTagKit

/// Filled symbols have parts cut out of them, such as the check in "checkmark.circle.fill".
/// Those parts must print as blank tape, not ink.
final class SymbolRenderTests: XCTestCase {
    private func ink(_ symbol: String) -> Int {
        let design = LabelDesign(name: "", segments: [.symbol(symbol)])
        return LabelRenderer.render(design).bitmap.pixels.filter { $0 }.count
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
}
