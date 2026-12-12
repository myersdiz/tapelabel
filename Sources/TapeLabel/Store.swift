import AppKit
import CoreBluetooth
import Foundation
import LetraTagKit
import SwiftUI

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
/// Changes are written at most about once a second, and before the app quits.
@MainActor
final class LabelStore: ObservableObject {
    @Published private(set) var library = LabelLibrary() { didSet { scheduleWrite() } }

    var saved: [LabelDesign] { library.saved }
    var history: [LabelDesign] { library.history }

    private let url: URL
    private var loading = false
    private var writeTask: Task<Void, Never>?
    private var dirty = false
    private var terminateObserver: NSObjectProtocol?

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TapeLabel", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("library.json")
        loading = true
        if let data = try? Data(contentsOf: url), let lib = try? JSONDecoder().decode(LabelLibrary.self, from: data) {
            library = lib
        }
        loading = false
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.flush() }
        }
    }

    private func scheduleWrite() {
        guard !loading else { return }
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
        guard dirty else { return }
        dirty = false
        if let data = try? JSONEncoder().encode(library) { try? data.write(to: url, options: .atomic) }
    }

    /// Applies a change only if it changes something, so unchanged edits don't redraw or write.
    private func update(_ change: (inout LabelLibrary) -> Bool) {
        var lib = library
        if change(&lib) { library = lib }
    }

    func keep(_ design: LabelDesign, baseline: LabelDesign) {
        update { $0.keep(design, baseline: baseline) }
    }

    func add(_ design: LabelDesign) { update { $0.add(design); return true } }
    func delete(_ id: LabelDesign.ID) { update { $0.delete(id); return true } }
    func recordPrint(_ design: LabelDesign) { update { $0.recordPrint(design); return true } }
    func removeFromHistory(_ id: LabelDesign.ID) { update { $0.history.removeAll { $0.id == id }; return true } }
    func clearHistory() { update { $0.history.removeAll(); return true } }
}

/// Editor state and actions shared by views and menu commands.
@MainActor
final class AppModel: ObservableObject {
    /// The label being edited. Every change is passed to the store, which keeps it once it differs from `baseline`.
    @Published var design: LabelDesign { didSet { store.keep(design, baseline: baseline) } }
    @Published var selection: Segment.ID?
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
        baseline = d
        design = d
        selection = d.segments.first?.id
    }

    func newLabel() { show(LabelDesign()) }

    /// Opens a label from My Labels, or a copy of anything else (such as a Template).
    func open(_ d: LabelDesign, asCopy: Bool = false) { show(asCopy ? d.duplicated() : d) }

    /// Opens the original of a Recently Printed label if it's still in My Labels, and otherwise a copy.
    func openFromHistory(_ entry: LabelDesign) { show(store.library.labelToOpen(fromHistory: entry).label) }

    /// Keeps a copy of the current label in My Labels and switches to it.
    func duplicateLabel() {
        let copy = design.duplicated(name: design.name + " copy")
        store.add(copy)
        show(copy)
        status = "Duplicated as “\(copy.name)”"
    }

    /// Deletes a label from My Labels. If it's the one open, a new label replaces it,
    /// so further edits don't bring the deleted label back.
    func deleteLabel(_ id: LabelDesign.ID) {
        store.delete(id)
        if design.id == id { newLabel() }
    }

    func add(_ type: SegmentType) {
        var seg = Segment(type: type)
        if type == .text { seg.text = "Text" }
        let insertAt = design.segments.firstIndex { $0.id == selection }.map { $0 + 1 } ?? design.segments.endIndex
        design.segments.insert(seg, at: insertAt)
        selection = seg.id
    }

    func removeSelected() {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        design.segments.remove(at: i)
        selection = design.segments.indices.contains(i) ? design.segments[i].id : design.segments.last?.id
    }

    func duplicateSelected() {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        var s = design.segments[i]
        s.id = UUID()
        design.segments.insert(s, at: i + 1)
        selection = s.id
    }

    func moveSelected(by delta: Int) {
        guard let i = design.segments.firstIndex(where: { $0.id == selection }) else { return }
        let j = i + delta
        guard design.segments.indices.contains(j) else { return }
        design.segments.swapAt(i, j)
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
