import AppKit
import LetraTagKit
import SwiftUI

@main
struct TapeLabelApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @StateObject private var model: AppModel

    init() {
        Prefs.registerDefaults()
        _model = StateObject(wrappedValue: AppModel(store: LabelStore(), printer: PrinterManager()))
    }

    var body: some Scene {
        WindowGroup("TapeLabel", id: "main") {
            ContentView()
                .environmentObject(model)
                .environmentObject(model.store)
                .environmentObject(model.printer)
                .frame(minWidth: 900, minHeight: 560)
        }
        .commands {
            // The app keeps its own undo history for labels, so ⌘Z in a text box undoes through it too.
            CommandGroup(replacing: .undoRedo) {
                Button(model.undoMenuTitle) { model.undo() }
                    .keyboardShortcut("z")
                    .disabled(model.undoHistory.undoName == nil)
                Button(model.redoMenuTitle) { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(model.undoHistory.redoName == nil)
            }
            CommandGroup(replacing: .newItem) {
                Button("New Label") { model.newLabel() }.keyboardShortcut("n")
            }
            CommandGroup(replacing: .saveItem) {
                // Labels are kept automatically, so there's no Save. ⇧⌘S is the macOS shortcut for Duplicate.
                Button("Duplicate Label") { model.duplicateLabel() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .printItem) {
                // Without a printer, ⌘P opens the printer list instead of doing nothing.
                Button("Print Label") { model.printOrConnect() }
                    .keyboardShortcut("p")
                    .disabled(model.printer.isPrinting)
            }
            CommandMenu("Label") {
                ForEach(SegmentType.allCases) { t in
                    Button("Add \(t.title)") { model.add(t) }
                }
                Divider()
                Button("Duplicate Element") { model.duplicateSelected() }.keyboardShortcut("d")
                Button("Delete Element") { model.removeSelected() }.keyboardShortcut(.delete, modifiers: [.command])
                Button("Move Element Left") { model.moveSelected(by: -1) }.keyboardShortcut("[", modifiers: [.command])
                Button("Move Element Right") { model.moveSelected(by: 1) }.keyboardShortcut("]", modifiers: [.command])
            }
        }

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(model.printer)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched as a bare SwiftPM executable instead of from the .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
