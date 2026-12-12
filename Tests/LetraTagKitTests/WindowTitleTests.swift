import XCTest
@testable import LetraTagKit

final class WindowTitleTests: XCTestCase {
    func testNewLabelIsMarked() {
        XCTAssertEqual(WindowTitle.text(name: "Shipping", isNew: true), "Shipping (new)")
        XCTAssertEqual(WindowTitle.text(name: "Shipping", isNew: false), "Shipping")
    }

    func testRenamingFromTheTitleDropsTheMarker() {
        XCTAssertEqual(WindowTitle.name(from: "Shipping (new)"), "Shipping")
        XCTAssertEqual(WindowTitle.name(from: "Pantry"), "Pantry")
        XCTAssertEqual(WindowTitle.name(from: "Pantry (new)  "), "Pantry")
    }

    func testTemplateIsNewUntilItChanges() {
        var lib = LabelLibrary()
        let opened = LabelDesign.templates[0].duplicated()
        XCTAssertFalse(lib.contains(opened.id))   // shown as "(new)"

        var edited = opened
        edited.segments[0].text = "Changed"
        lib.keep(edited, baseline: opened)
        XCTAssertTrue(lib.contains(edited.id))    // shown by name alone
    }
}
