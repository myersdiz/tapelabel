import CoreBluetooth
import Foundation
import LetraTagKit
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// UserDefaults-backed calibration settings (bound with @AppStorage in SettingsView).
enum Prefs {
    static let printableRows = "printableRows"
    static let columnsPerMM = "columnsPerMM"
    static let stretch = "stretch"
    static let flipVertical = "flipVertical"
    static let rowOffset = "rowOffset"
    static let skipChunk27 = "skipChunk27"
    static let writeMode = "writeMode"          // auto | withResponse | withoutResponse
    static let resultTimeoutKey = "resultTimeout"
    static let verbose = "verboseLog"
    static let chunkMode = "chunkMode"          // fitPacket | legacy500

    /// Settings that come from reverse-engineering the printer. Restore Defaults on the Printer calibration tab resets these.
    static let calibrationKeys = [printableRows, columnsPerMM, stretch, flipVertical, rowOffset,
                                  skipChunk27, writeMode, chunkMode, resultTimeoutKey, verbose]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            printableRows: 30, columnsPerMM: 7.87, stretch: 2.0,
            flipVertical: true, rowOffset: 1, skipChunk27: true,
            writeMode: "auto", chunkMode: "fitPacket", resultTimeoutKey: 30.0, verbose: false,
        ])
    }

    private static var d: UserDefaults { .standard }

    static var render: RenderSettings {
        RenderSettings(printableRows: min(32, max(8, d.integer(forKey: printableRows))),
                       columnsPerMM: max(1, d.double(forKey: columnsPerMM)),
                       stretch: max(0.5, d.double(forKey: stretch)))
    }

    static var encoding: EncodingOptions {
        EncodingOptions(flipVertical: d.bool(forKey: flipVertical), rowOffset: d.integer(forKey: rowOffset),
                        skipChunkIndex27: d.bool(forKey: skipChunk27))
    }

    static var fitChunksToPacket: Bool { d.string(forKey: chunkMode) != "legacy500" }

    static var resultTimeout: Double { max(3, d.double(forKey: resultTimeoutKey)) }
    static var verboseLog: Bool { d.bool(forKey: verbose) }

    static func writeType(for c: CBCharacteristic) -> CBCharacteristicWriteType {
        switch d.string(forKey: writeMode) {
        case "withResponse": return .withResponse
        case "withoutResponse": return .withoutResponse
        default:
            // Chunks are up to 503 bytes; only acknowledged (long) writes reliably carry that.
            return c.properties.contains(.write) ? .withResponse : .withoutResponse
        }
    }
}

/// My Labels and Recently Printed, kept as JSON in Application Support.
/// Changes are written at most about once a second, and before the app quits or, on iPhone, leaves the screen.
@MainActor
final class LabelStore: ObservableObject {
    @Published private(set) var library = LabelLibrary() { didSet { scheduleWrite() } }

    var saved: [LabelDesign] { library.saved }
    var history: [LabelDesign] { library.history }

    /// A problem reading or saving the library, to show the user.
    @Published var problem: String?

    private let file: LibraryFile
    /// Set when the library file couldn't be read or moved aside: saving would overwrite it.
    private var savingBlocked = false
    /// Set after a failed save has been reported, until a save works again.
    private var saveFailureReported = false
    private var loading = false
    private var writeTask: Task<Void, Never>?
    private var dirty = false
    private var closingObserver: NSObjectProtocol?

    /// The last sure chance to save. iOS ends apps in the background without telling them.
    private static var closing: Notification.Name {
        #if os(macOS)
        NSApplication.willTerminateNotification
        #else
        UIApplication.didEnterBackgroundNotification
        #endif
    }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TapeLabel", isDirectory: true)
        file = LibraryFile(url: dir.appendingPathComponent("library.json"))
        loading = true
        switch file.load() {
        case .empty:
            break
        case .loaded(let lib):
            library = lib
        case .unreadable(let movedTo?, let reason):
            problem = "Your saved labels couldn’t be read, so TapeLabel started with an empty library. "
                + "The file was kept as “\(movedTo.lastPathComponent)” in \(dir.path).\n\n\(reason)"
        case .unreadable(nil, let reason):
            savingBlocked = true
            problem = "Your saved labels couldn’t be read, and TapeLabel won’t save changes so the file isn’t overwritten. "
                + "It’s at \(file.url.path).\n\n\(reason)"
        }
        loading = false
        closingObserver = NotificationCenter.default.addObserver(
            forName: Self.closing, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    private func scheduleWrite() {
        guard !loading, !savingBlocked else { return }
        dirty = true
        writeTask?.cancel()
        writeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes any pending changes now.
    func flush() {
        writeTask?.cancel()
        writeTask = nil
        guard dirty, !savingBlocked else { return }
        do {
            try file.save(library)
            dirty = false
            saveFailureReported = false
        } catch {
            // Keep the changes and try again with the next one. Say so once, not on every retry.
            guard !saveFailureReported else { return }
            saveFailureReported = true
            problem = "Your labels couldn’t be saved. TapeLabel will keep trying.\n\n\(error.localizedDescription)"
        }
    }

    /// Applies a change only if it changes something, so unchanged edits don't redraw or write.
    private func update(_ change: (inout LabelLibrary) -> Bool) {
        var lib = library
        if change(&lib) { library = lib }
    }

    func keep(_ design: LabelDesign, baseline: LabelDesign) {
        update { $0.keep(design, baseline: baseline) }
    }

    func rename(_ id: LabelDesign.ID, to name: String) { update { $0.rename(id, to: name) } }
    func add(_ design: LabelDesign) { update { $0.add(design); return true } }
    /// Deletes a label from My Labels and returns it and its position, for undo.
    @discardableResult
    func delete(_ id: LabelDesign.ID) -> (label: LabelDesign, index: Int)? {
        var result: (label: LabelDesign, index: Int)?
        update { result = $0.delete(id); return result != nil }
        return result
    }

    func restore(_ label: LabelDesign, at index: Int) { update { $0.restore(label, at: index); return true } }
    func recordPrint(_ design: LabelDesign) { update { $0.recordPrint(design); return true } }
    func removeFromHistory(_ id: LabelDesign.ID) { update { $0.history.removeAll { $0.id == id }; return true } }
    func clearHistory() { update { $0.history.removeAll(); return true } }
}

/// Editor state and actions shared by views and menu commands.
@MainActor
final class AppModel: ObservableObject {
    /// The label being edited. Every change is passed to the store, which keeps it once it differs from `baseline`.
    @Published var design: LabelDesign {
        didSet {
            store.keep(design, baseline: baseline)
            recordUndo(from: oldValue)
        }
    }
    @Published var selection: Segment.ID?
    /// A Text Element just added: the inspector puts the cursor in its text, with the placeholder selected.
    @Published var focusTextOf: Segment.ID?
    @Published var copies = 1
    @Published var status: String?
    @Published var errorMessage: String?
    @Published var showInspector = true
    /// Whether the printer list (the popover on the toolbar's printer status) is open.
    @Published var showPrinterList = false
    /// "Not Now" on the "Connect to…?" bar hides it until the app is next launched.
    @Published var connectSuggestionDismissed = false

    let store: LabelStore
    let printer: PrinterManager
    /// How the current label looked when it was opened.
    private var baseline: LabelDesign

    /// A step on the undo or redo stack.
    enum UndoStep {
        /// Put the open label back to this state.
        case design(LabelDesign)
        /// Put a deleted label back in My Labels (and reopen it if it was open).
        case restoreLabel(LabelDesign, index: Int, wasOpen: Bool)
        /// Delete a label from My Labels again (redo of a restore).
        case deleteLabel(LabelDesign, index: Int, wasOpen: Bool)
    }

    /// Kept for the open label only: opening another label starts a fresh history.
    @Published private(set) var undoHistory = UndoHistory<UndoStep>()
    /// Set while a change shouldn't be recorded: opening a label, or applying undo or redo.
    private var recordingPaused = false
    /// The name for the next change, when a command (not an edit in the inspector) makes it.
    private var commandName: String?

    init(store: LabelStore, printer: PrinterManager) {
        self.store = store
        self.printer = printer
        let first = LabelDesign()
        _design = Published(initialValue: first)
        baseline = first
        selection = first.segments.first?.id
    }

    func render() -> RenderResult { LabelRenderer.render(design, settings: Prefs.render) }

    private func show(_ d: LabelDesign) {
        recordingPaused = true
        baseline = d
        design = d
        recordingPaused = false
        selection = d.segments.first?.id
        undoHistory.removeAll()
    }

    // MARK: Undo

    private func recordUndo(from old: LabelDesign) {
        guard !recordingPaused, !design.hasSameContent(as: old) else { return }
        if let name = commandName {
            undoHistory.record(.design(old), name: name)
        } else {
            let change = design.describeChange(from: old)
            undoHistory.record(.design(old), name: change.name, coalesceKey: change.coalesceKey)
        }
    }

    /// Makes a change with a name for the Edit menu, as its own undo step.
    private func perform(_ name: String, _ change: () -> Void) {
        commandName = name
        change()
        commandName = nil
    }

    var undoMenuTitle: String { undoHistory.undoName.map { "Undo \($0)" } ?? "Undo" }
    var redoMenuTitle: String { undoHistory.redoName.map { "Redo \($0)" } ?? "Redo" }

    func undo() {
        guard let step = undoHistory.undo(inverse: inverse) else { return }
        apply(step)
    }

    func redo() {
        guard let step = undoHistory.redo(inverse: inverse) else { return }
        apply(step)
    }

    /// The step that reverses applying `step`, worked out before it's applied.
    private func inverse(_ step: UndoStep) -> UndoStep {
        switch step {
        case .design: .design(design)
        case let .restoreLabel(l, i, open): .deleteLabel(l, index: i, wasOpen: open)
        case let .deleteLabel(l, i, open): .restoreLabel(l, index: i, wasOpen: open)
        }
    }

    private func apply(_ step: UndoStep) {
        recordingPaused = true
        defer { recordingPaused = false }
        switch step {
        case .design(let d):
            let before = Set(design.segments.map(\.id))
            design = d
            // Select what came back (such as an undeleted element), or keep a selection that still exists.
            if let restored = d.segments.first(where: { !before.contains($0.id) }) {
                selection = restored.id
            } else if !d.segments.contains(where: { $0.id == selection }) {
                selection = d.segments.first?.id
            }
        case let .restoreLabel(label, index, wasOpen):
            store.restore(label, at: index)
            if wasOpen {
                baseline = label
                design = label
                selection = label.segments.first?.id
            }
        case let .deleteLabel(label, _, wasOpen):
            store.delete(label.id)
            if wasOpen {
                let blank = LabelDesign()
                baseline = blank
                design = blank
                selection = blank.segments.first?.id
            }
        }
    }

    func newLabel() { show(LabelDesign()) }

    /// Opens a label from My Labels, or a copy of anything else (such as a Template).
    func open(_ d: LabelDesign, asCopy: Bool = false) { show(asCopy ? d.duplicated() : d) }

    /// Opens the original of a Recently Printed label if it's still in My Labels, and otherwise a copy.
    func openFromHistory(_ entry: LabelDesign) { show(store.library.labelToOpen(fromHistory: entry).label) }

    /// Keeps a copy of the current label in My Labels and switches to it.
    func duplicateLabel() {
        let copy = design.duplicated(name: design.displayName + " copy")
        store.add(copy)
        show(copy)
        status = "Duplicated as “\(copy.displayName)”"
    }

    /// Deletes a label from My Labels. If it's the one open, a new label replaces it,
    /// so further edits don't bring the deleted label back.
    func deleteLabel(_ id: LabelDesign.ID) {
        guard let (label, index) = store.delete(id) else { return }
        let wasOpen = design.id == id
        if wasOpen { newLabel() }
        // Recorded after newLabel(), which starts a fresh history, so the deletion stays undoable.
        undoHistory.record(.restoreLabel(label, index: index, wasOpen: wasOpen), name: "Delete Label")
    }

    /// Renames a label in My Labels. The open label is renamed through the editor, so later edits keep the name
    /// and the rename can be undone.
    func renameLabel(_ id: LabelDesign.ID, to name: String) {
        if design.id == id { design.rename(name) } else { store.rename(id, to: name) }
    }

    func add(_ type: SegmentType) {
        var seg = Segment(type: type)
        if type == .text { seg.text = "Text" }
        let insertAt = design.segments.firstIndex { $0.id == selection }.map { $0 + 1 } ?? design.segments.endIndex
        perform("Add \(type.title)") { design.segments.insert(seg, at: insertAt) }
        selection = seg.id
        if type == .text {
            showInspector = true
            focusTextOf = seg.id
        }
    }

    func removeSelected() {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        perform("Delete Element") { _ = design.segments.remove(at: i) }
        selection = design.segments.indices.contains(i) ? design.segments[i].id : design.segments.last?.id
    }

    func duplicateSelected() {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        var s = design.segments[i]
        s.id = UUID()
        perform("Duplicate Element") { design.segments.insert(s, at: i + 1) }
        selection = s.id
    }

    func moveSelected(by delta: Int) {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        let j = i + delta
        guard design.segments.indices.contains(j) else { return }
        perform("Move Element") { design.segments.swapAt(i, j) }
    }

    /// Moves an Element to where another one is, as one undo step. Returns false if either isn't on this label.
    @discardableResult
    func moveElement(_ id: Segment.ID, to target: Segment.ID) -> Bool {
        guard let from = design.segments.firstIndex(where: { $0.id == id }),
              let to = design.segments.firstIndex(where: { $0.id == target }) else { return false }
        guard from != to else { return true }
        var segments = design.segments
        segments.insert(segments.remove(at: from), at: to)
        perform("Move Element") { design.segments = segments }
        selection = id
        return true
    }

    /// Set synchronously so a double-click (or ⌘P + click) can't queue a second job before printing state updates.
    private var submitting = false

    /// Prints, or opens the printer list when no printer is connected.
    func printOrConnect() {
        if printer.isConnected { print() } else { showPrinterList = true }
    }

    func print() {
        guard !submitting, !printer.isPrinting else { return }
        let result = render()
        guard !result.bitmap.isBlank || design.invert else {
            errorMessage = "The label is empty."
            return
        }
        submitting = true
        Task {
            defer { submitting = false }
            do {
                let r = try await printer.print(result.bitmap, copies: copies)
                status = r.description
                store.recordPrint(design)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func printTestPattern() {
        guard !submitting, !printer.isPrinting else { return }
        submitting = true
        Task {
            defer { submitting = false }
            do {
                let r = try await printer.print(LabelRenderer.testPattern(settings: Prefs.render), copies: 1)
                status = "Test pattern: \(r.description)"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
