import Foundation

public extension LabelDesign {
    /// True when both describe the same label, ignoring when it was last modified.
    func hasSameContent(as other: LabelDesign) -> Bool {
        var a = self, b = other
        a.modified = .distantPast
        b.modified = .distantPast
        return a == b
    }
}

/// My Labels and Recently Printed, and the rules for what gets kept in them.
public struct LabelLibrary: Codable, Equatable, Sendable {
    /// My Labels, in the order they were first kept (newest first).
    public var saved: [LabelDesign] = []
    /// Recently Printed, newest first. Entries keep the printed label's id, so they can lead back to it.
    public var history: [LabelDesign] = []

    public static let historyLimit = 30

    public init(saved: [LabelDesign] = [], history: [LabelDesign] = []) {
        self.saved = saved
        self.history = history
    }

    public func contains(_ id: LabelDesign.ID) -> Bool { saved.contains { $0.id == id } }

    /// Keeps the label being edited. A label is added to My Labels only once it differs from
    /// `baseline` (how it looked when it was opened); after that, every change is kept.
    /// Returns true if My Labels changed.
    @discardableResult
    public mutating func keep(_ design: LabelDesign, baseline: LabelDesign, now: Date = Date()) -> Bool {
        if let i = saved.firstIndex(where: { $0.id == design.id }) {
            guard !saved[i].hasSameContent(as: design) else { return false }
            var d = design
            d.modified = now
            saved[i] = d
            return true
        }
        guard !design.hasSameContent(as: baseline) else { return false }
        var d = design
        d.modified = now
        saved.insert(d, at: 0)
        return true
    }

    /// Renames a label in My Labels. Returns false if it isn't there.
    @discardableResult
    public mutating func rename(_ id: LabelDesign.ID, to newName: String, now: Date = Date()) -> Bool {
        guard let i = saved.firstIndex(where: { $0.id == id }) else { return false }
        saved[i].rename(newName)
        saved[i].modified = now
        return true
    }

    /// Adds a label to My Labels straight away, whether or not it has changed.
    public mutating func add(_ design: LabelDesign, now: Date = Date()) {
        var d = design
        d.modified = now
        saved.removeAll { $0.id == d.id }
        saved.insert(d, at: 0)
    }

    /// Removes a label from My Labels. Recently Printed keeps its record of the print.
    /// Returns the label and where it was, so the deletion can be undone with `restore(_:at:)`.
    @discardableResult
    public mutating func delete(_ id: LabelDesign.ID) -> (label: LabelDesign, index: Int)? {
        guard let i = saved.firstIndex(where: { $0.id == id }) else { return nil }
        return (saved.remove(at: i), i)
    }

    /// Puts a deleted label back in My Labels where it was.
    public mutating func restore(_ label: LabelDesign, at index: Int) {
        saved.removeAll { $0.id == label.id }
        saved.insert(label, at: min(max(0, index), saved.count))
    }

    public mutating func recordPrint(_ design: LabelDesign, now: Date = Date()) {
        var d = design
        d.modified = now
        history.removeAll { $0.id == d.id || Self.samePrint($0, d) }
        history.insert(d, at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
    }

    /// What clicking a Recently Printed entry opens: the original in My Labels if it still exists,
    /// and otherwise a copy of what was printed. `isOriginal` is false for the copy.
    public func labelToOpen(fromHistory entry: LabelDesign) -> (label: LabelDesign, isOriginal: Bool) {
        if let original = saved.first(where: { $0.id == entry.id }) { return (original, true) }
        return (entry.duplicated(), false)
    }

    /// Prints of different labels that look the same, so Recently Printed doesn't list them twice.
    private static func samePrint(_ a: LabelDesign, _ b: LabelDesign) -> Bool {
        a.segments.map(\.summary) == b.segments.map(\.summary) && a.frame == b.frame
    }
}
