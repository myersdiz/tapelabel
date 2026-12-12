import XCTest
@testable import LetraTagKit

final class LabelLibraryTests: XCTestCase {
    func testUnchangedLabelIsNotKept() {
        var lib = LabelLibrary()
        let blank = LabelDesign()
        XCTAssertFalse(lib.keep(blank, baseline: blank))

        let template = LabelDesign.templates[0].duplicated()
        XCTAssertFalse(lib.keep(template, baseline: template))
        XCTAssertTrue(lib.saved.isEmpty)
    }

    func testOnlyTheModifiedDateChangingDoesNotCount() {
        var lib = LabelLibrary()
        let opened = LabelDesign()
        var touched = opened
        touched.modified = opened.modified.addingTimeInterval(60)
        XCTAssertFalse(lib.keep(touched, baseline: opened))
        XCTAssertTrue(lib.saved.isEmpty)
    }

    func testLabelIsKeptOnceChangedThenUpdatedInPlace() {
        var lib = LabelLibrary(saved: [LabelDesign(name: "Older", segments: [.text("x")])])
        let opened = LabelDesign.templates[2].duplicated()
        var edited = opened
        edited.name = "Spices"
        XCTAssertTrue(lib.keep(edited, baseline: opened))
        XCTAssertEqual(lib.saved.map(\.name), ["Spices", "Older"])

        edited.segments[0].text = "Paprika"
        XCTAssertTrue(lib.keep(edited, baseline: opened))
        XCTAssertEqual(lib.saved.count, 2)
        XCTAssertEqual(lib.saved[0].segments[0].text, "Paprika")

        // Undoing the change back to how it was opened still keeps the label, now unchanged.
        XCTAssertTrue(lib.keep(opened, baseline: opened))
        XCTAssertEqual(lib.saved.count, 2)
        XCTAssertEqual(lib.saved[0].segments[0].text, opened.segments[0].text)
    }

    func testKeepingAnUnchangedKeptLabelDoesNothing() {
        let label = LabelDesign(name: "Kept", segments: [.text("A")])
        var lib = LabelLibrary(saved: [label])
        XCTAssertFalse(lib.keep(label, baseline: label))
    }

    func testRecentlyPrintedOpensTheOriginalWhileItExists() {
        var original = LabelDesign(name: "Kitchen", segments: [.text("Kitchen")])
        var lib = LabelLibrary()
        lib.add(original)
        lib.recordPrint(original)
        XCTAssertEqual(lib.history.first?.id, original.id)

        // Edits made after printing are what opens.
        original.segments[0].text = "Pantry"
        lib.keep(original, baseline: original)
        let opened = lib.labelToOpen(fromHistory: lib.history[0])
        XCTAssertTrue(opened.isOriginal)
        XCTAssertEqual(opened.label.id, original.id)
        XCTAssertEqual(opened.label.segments[0].text, "Pantry")
    }

    func testRecentlyPrintedOpensACopyOnceTheOriginalIsDeleted() {
        let original = LabelDesign(name: "Kitchen", segments: [.text("Kitchen")])
        var lib = LabelLibrary()
        lib.add(original)
        lib.recordPrint(original)
        lib.delete(original.id)

        XCTAssertTrue(lib.saved.isEmpty)
        XCTAssertEqual(lib.history.count, 1, "deleting from My Labels keeps the print record")
        let opened = lib.labelToOpen(fromHistory: lib.history[0])
        XCTAssertFalse(opened.isOriginal)
        XCTAssertNotEqual(opened.label.id, original.id)
        XCTAssertEqual(opened.label.segments.map(\.text), ["Kitchen"])
    }

    func testRecentlyPrintedListsEachLabelOnceNewestFirst() {
        var lib = LabelLibrary()
        let a = LabelDesign(name: "A", segments: [.text("A")])
        let b = LabelDesign(name: "B", segments: [.text("B")])
        lib.recordPrint(a)
        lib.recordPrint(b)
        lib.recordPrint(a)
        XCTAssertEqual(lib.history.map(\.name), ["A", "B"])

        for i in 0..<(LabelLibrary.historyLimit + 5) {
            lib.recordPrint(LabelDesign(name: "\(i)", segments: [.text("\(i)")]))
        }
        XCTAssertEqual(lib.history.count, LabelLibrary.historyLimit)
    }

    func testLibraryReadsTheExistingFileFormat() throws {
        let label = LabelDesign(name: "Old", segments: [.text("Old")])
        struct OldLibrary: Codable { var saved: [LabelDesign]; var history: [LabelDesign] }
        let data = try JSONEncoder().encode(OldLibrary(saved: [label], history: []))
        let lib = try JSONDecoder().decode(LabelLibrary.self, from: data)
        XCTAssertEqual(lib.saved.map(\.id), [label.id])
    }
}
