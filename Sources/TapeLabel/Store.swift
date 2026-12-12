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

/// Saved labels and print history, as JSON in Application Support.
@MainActor
final class LabelStore: ObservableObject {
    @Published var saved: [LabelDesign] = [] { didSet { persist() } }
    @Published var history: [LabelDesign] = [] { didSet { persist() } }

    private struct Library: Codable {
        var saved: [LabelDesign]
        var history: [LabelDesign]
    }

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TapeLabel", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("library.json")
    }()

    private var loading = false

    init() {
        loading = true
        if let data = try? Data(contentsOf: url), let lib = try? JSONDecoder().decode(Library.self, from: data) {
            saved = lib.saved
            history = lib.history
        }
        loading = false
    }

    private func persist() {
        guard !loading else { return }
        let lib = Library(saved: saved, history: history)
        if let data = try? JSONEncoder().encode(lib) { try? data.write(to: url, options: .atomic) }
    }

    func save(_ design: LabelDesign) {
        var d = design
        d.modified = Date()
        if let i = saved.firstIndex(where: { $0.id == d.id }) { saved[i] = d } else { saved.insert(d, at: 0) }
    }

    func delete(_ id: UUID) {
        saved.removeAll { $0.id == id }
        history.removeAll { $0.id == id }
    }

    func recordPrint(_ design: LabelDesign) {
        var d = design.duplicated()
        d.name = design.name
        history.removeAll { $0.segments.map(\.summary) == d.segments.map(\.summary) && $0.frame == d.frame }
        history.insert(d, at: 0)
        if history.count > 30 { history.removeLast(history.count - 30) }
    }
}

/// Editor state and actions shared by views and menu commands.
@MainActor
final class AppModel: ObservableObject {
    @Published var design = LabelDesign()
    @Published var selection: Segment.ID?
    @Published var copies = 1
    @Published var status: String?
    @Published var errorMessage: String?
    @Published var showInspector = true

    let store: LabelStore
    let printer: PrinterManager

    init(store: LabelStore, printer: PrinterManager) {
        self.store = store
        self.printer = printer
        selection = design.segments.first?.id
    }

    var isSaved: Bool { store.saved.contains { $0.id == design.id } }

    func render() -> RenderResult { LabelRenderer.render(design, settings: Prefs.render) }

    func newLabel() {
        design = LabelDesign()
        selection = design.segments.first?.id
    }

    func open(_ d: LabelDesign, asCopy: Bool = false) {
        design = asCopy ? d.duplicated() : d
        selection = design.segments.first?.id
    }

    func save() {
        store.save(design)
        status = "Saved “\(design.name)”"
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
