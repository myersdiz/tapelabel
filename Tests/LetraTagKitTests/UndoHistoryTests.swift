import XCTest
@testable import LetraTagKit

final class UndoHistoryTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 0)

    func testUndoAndRedoRoundTrip() {
        var h = UndoHistory<Int>()
        var value = 1
        h.record(value, name: "Set 2", now: t0); value = 2
        h.record(value, name: "Set 3", now: t0.addingTimeInterval(10)); value = 3
        XCTAssertEqual(h.undoName, "Set 3")

        let current = value
        value = h.undo(inverse: { _ in current })!
        XCTAssertEqual(value, 2)
        XCTAssertEqual(h.redoName, "Set 3")

        let now2 = value
        value = h.redo(inverse: { _ in now2 })!
        XCTAssertEqual(value, 3)
        XCTAssertEqual(h.undoName, "Set 3")
        XCTAssertNil(h.redoName)
    }

    func testQuickEditsWithTheSameKeyMergeIntoOneStep() {
        var h = UndoHistory<String>(coalesceWindow: 1.5)
        h.record("", name: "Edit Text", coalesceKey: "a", now: t0)
        h.record("K", name: "Edit Text", coalesceKey: "a", now: t0.addingTimeInterval(0.4))
        h.record("Ki", name: "Edit Text", coalesceKey: "a", now: t0.addingTimeInterval(0.8))
        XCTAssertEqual(h.undoStack.count, 1)
        XCTAssertEqual(h.undo(inverse: { $0 }), "", "undo goes back to before the burst")
    }

    func testAPauseOrADifferentKeyStartsANewStep() {
        var h = UndoHistory<String>(coalesceWindow: 1.5)
        h.record("", name: "Edit Text", coalesceKey: "a", now: t0)
        h.record("Kit", name: "Edit Text", coalesceKey: "a", now: t0.addingTimeInterval(3))
        h.record("x", name: "Edit Symbol", coalesceKey: "b", now: t0.addingTimeInterval(3.1))
        h.record("y", name: "Delete Element", now: t0.addingTimeInterval(3.2))
        h.record("z", name: "Delete Element", now: t0.addingTimeInterval(3.3))
        XCTAssertEqual(h.undoStack.count, 5, "commands without a key never merge")
    }

    func testANewChangeClearsRedo() {
        var h = UndoHistory<Int>()
        h.record(0, name: "A", now: t0)
        _ = h.undo(inverse: { $0 })
        XCTAssertNotNil(h.redoName)
        h.record(1, name: "B", now: t0)
        XCTAssertNil(h.redoName)
    }

    func testDescribeChange() {
        let old = LabelDesign(name: "L", segments: [.text("A"), .symbol("star.fill")])
        var d = old
        d.segments[0].text = "AB"
        XCTAssertEqual(d.describeChange(from: old).name, "Edit Text")
        XCTAssertEqual(d.describeChange(from: old).coalesceKey, "element:\(old.segments[0].id)")

        d = old; d.name = "M"
        XCTAssertEqual(d.describeChange(from: old).name, "Rename Label")

        d = old; d.marginMM = 9
        XCTAssertEqual(d.describeChange(from: old).name, "Change Label Settings")

        d = old; d.segments.swapAt(0, 1)
        XCTAssertEqual(d.describeChange(from: old).name, "Move Element")
    }

    func testDeletedLabelIsRestoredWhereItWas() {
        let a = LabelDesign(name: "A", segments: [.text("A")])
        let b = LabelDesign(name: "B", segments: [.text("B")])
        let c = LabelDesign(name: "C", segments: [.text("C")])
        var lib = LabelLibrary(saved: [a, b, c])
        let deleted = lib.delete(b.id)!
        XCTAssertEqual(deleted.index, 1)
        XCTAssertNil(lib.delete(b.id))
        lib.restore(deleted.label, at: deleted.index)
        XCTAssertEqual(lib.saved.map(\.name), ["A", "B", "C"])
    }
}
