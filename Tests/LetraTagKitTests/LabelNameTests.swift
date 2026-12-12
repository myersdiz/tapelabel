import XCTest
@testable import LetraTagKit

final class LabelNameTests: XCTestCase {
    func testNewLabelIsNamedFromItsText() {
        var label = LabelDesign()
        label.segments = [.text("Kitchen")]
        XCTAssertEqual(label.displayName, "Kitchen")
    }

    func testNameUsesFirstTextElementAndFirstLine() {
        var label = LabelDesign()
        label.segments = [.symbol("bolt.fill"), .text("  \nCHARGER\nspare "), .text("Other")]
        XCTAssertEqual(label.displayName, "CHARGER")
    }

    func testLongTextIsShortened() {
        var label = LabelDesign()
        label.segments = [.text(String(repeating: "a", count: 60))]
        XCTAssertEqual(label.displayName, String(repeating: "a", count: 40) + "…")
    }

    func testNoTextKeepsUntitled() {
        var label = LabelDesign()
        label.segments = [.symbol("heart.fill"), Segment(type: .spacer)]
        XCTAssertEqual(label.displayName, "Untitled Label")
    }

    func testTypedNameStopsFollowingText() {
        var label = LabelDesign()
        label.segments = [.text("Kitchen")]
        label.rename("Drawer")
        label.segments[0].text = "Spoons"
        XCTAssertEqual(label.displayName, "Drawer")
    }

    func testClearingTheNameFollowsTextAgain() {
        var label = LabelDesign()
        label.rename("Drawer")
        label.rename("   ")
        label.segments = [.text("Spoons")]
        XCTAssertEqual(label.displayName, "Spoons")
    }

    func testTemplatesKeepTheirNames() {
        let gift = LabelDesign.templates.first { $0.name == "Gift" }!.duplicated()
        XCTAssertEqual(gift.displayName, "Gift")
    }

    /// Labels saved before names followed the text have no flag. "Untitled Label" ones take their text;
    /// any other name was chosen by someone and stays.
    func testOlderSavedLabels() throws {
        let untitled = try decodeOld(name: "Untitled Label", text: "I love taco bell")
        XCTAssertEqual(untitled.displayName, "I love taco bell")
        let named = try decodeOld(name: "Pantry", text: "Flour")
        XCTAssertEqual(named.displayName, "Pantry")
    }

    func testRenameInMyLabels() {
        var label = LabelDesign()
        label.segments = [.text("Hello")]
        var lib = LabelLibrary(saved: [label])
        XCTAssertTrue(lib.rename(label.id, to: "Front door"))
        XCTAssertEqual(lib.saved[0].displayName, "Front door")
        XCTAssertFalse(lib.rename(UUID(), to: "Nothing"))
    }

    private func decodeOld(name: String, text: String) throws -> LabelDesign {
        var label = LabelDesign(name: name, segments: [.text(text)])
        label.hasCustomName = nil
        let json = try JSONEncoder().encode(label)
        XCTAssertFalse(String(decoding: json, as: UTF8.self).contains("hasCustomName"))
        return try JSONDecoder().decode(LabelDesign.self, from: json)
    }
}
