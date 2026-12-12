import Foundation

/// Undo and redo stacks of steps, each with a name for the Edit menu ("Undo Delete Element").
/// Quick edits that share a coalescing key merge into one step, so typing undoes a burst at a time.
public struct UndoHistory<Step> {
    public struct Entry {
        public var step: Step
        public var name: String
        var key: String?
        var time: Date
    }

    public private(set) var undoStack: [Entry] = []
    public private(set) var redoStack: [Entry] = []

    /// Edits with the same key closer together than this merge into one step.
    public var coalesceWindow: TimeInterval
    public var limit: Int

    public init(coalesceWindow: TimeInterval = 1.5, limit: Int = 200) {
        self.coalesceWindow = coalesceWindow
        self.limit = limit
    }

    public var undoName: String? { undoStack.last?.name }
    public var redoName: String? { redoStack.last?.name }

    /// Records a step that undoes a change just made. With a `coalesceKey`, a step recorded soon after
    /// another with the same key merges into it, keeping the earlier (older) step.
    public mutating func record(_ step: Step, name: String, coalesceKey: String? = nil, now: Date = Date()) {
        redoStack.removeAll()
        if let key = coalesceKey, var last = undoStack.last, last.key == key,
           now.timeIntervalSince(last.time) < coalesceWindow {
            last.time = now
            undoStack[undoStack.count - 1] = last
            return
        }
        undoStack.append(Entry(step: step, name: name, key: coalesceKey, time: now))
        if undoStack.count > limit { undoStack.removeFirst(undoStack.count - limit) }
    }

    /// Takes the newest step to apply. `inverse` gives the step that reverses applying it, which goes on the redo stack.
    public mutating func undo(inverse: (Step) -> Step) -> Step? {
        guard let e = undoStack.popLast() else { return nil }
        redoStack.append(Entry(step: inverse(e.step), name: e.name, key: nil, time: .distantPast))
        return e.step
    }

    public mutating func redo(inverse: (Step) -> Step) -> Step? {
        guard let e = redoStack.popLast() else { return nil }
        undoStack.append(Entry(step: inverse(e.step), name: e.name, key: nil, time: .distantPast))
        return e.step
    }

    public mutating func removeAll() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}

public extension LabelDesign {
    /// Names a change made by editing (not by a named command such as Delete Element),
    /// and the key that lets quick repeats of the same kind of edit merge into one undo step.
    func describeChange(from old: LabelDesign) -> (name: String, coalesceKey: String) {
        if name != old.name { return ("Rename Label", "name") }
        let ids = segments.map(\.id), oldIDs = old.segments.map(\.id)
        if ids != oldIDs {
            if Set(ids) == Set(oldIDs) { return ("Move Element", "order") }
            return ("Change Elements", "elements")
        }
        let changed = zip(segments, old.segments).filter { $0 != $1 }.map(\.0)
        if changed.count == 1, let s = changed.first { return ("Edit \(s.type.title)", "element:\(s.id)") }
        if changed.isEmpty { return ("Change Label Settings", "label") }
        return ("Change Elements", "elements")
    }
}
