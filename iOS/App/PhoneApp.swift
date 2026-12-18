import LetraTagKit
import SwiftUI
import UIKit

@main
struct PhoneApp: App {
    @StateObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var backgroundPrint = UIBackgroundTaskIdentifier.invalid

    init() {
        Prefs.registerDefaults()
        _model = StateObject(wrappedValue: AppModel(store: LabelStore(), printer: PrinterManager()))
    }

    var body: some Scene {
        WindowGroup {
            PhoneRoot()
                .environmentObject(model)
                .environmentObject(model.store)
                .environmentObject(model.printer)
                // The printer is fed over Bluetooth while it prints, so don't let the screen lock or iOS pause the app midway.
                .onReceive(model.printer.$state.map { if case .printing = $0 { true } else { false } }.removeDuplicates()) { printing in
                    UIApplication.shared.isIdleTimerDisabled = printing
                    if !printing { endBackgroundPrint() }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background, model.printer.isPrinting, backgroundPrint == .invalid {
                        backgroundPrint = UIApplication.shared.beginBackgroundTask(withName: "Print label") { endBackgroundPrint() }
                    } else if phase == .active {
                        endBackgroundPrint()
                    }
                }
        }
    }

    private func endBackgroundPrint() {
        guard backgroundPrint != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundPrint)
        backgroundPrint = .invalid
    }
}

/// The library, with the editor opening on top of it. The Mac app shows both side by side.
struct PhoneRoot: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: LabelStore
    @State private var editing = false

    var body: some View {
        NavigationStack {
            LibraryScreen(editing: $editing)
                .navigationDestination(isPresented: $editing) { EditorScreen() }
        }
        .statusMessage()
        .printProblemAlert(active: !model.showPrinterList)
        .alert("Problem with My Labels", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") { store.problem = nil }
        } message: {
            Text(store.problem ?? "")
        }
        .sheet(isPresented: $model.showPrinterList) { PrinterScreen() }
    }
}

// MARK: - Messages

extension View {
    /// Shows the model's latest status, such as how a print went, for a few seconds.
    func statusMessage() -> some View { modifier(StatusMessage()) }

    /// Says why a print failed. `active` is false while a sheet covers this view, as the sheet shows it instead.
    func printProblemAlert(active: Bool = true) -> some View { modifier(PrintProblemAlert(active: active)) }
}

private struct StatusMessage: ViewModifier {
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let s = model.status {
                    Text(s)
                        .font(.callout)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 8)
                        .padding(.horizontal)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .task(id: s) {
                            UIAccessibility.post(notification: .announcement, argument: s)
                            try? await Task.sleep(for: .seconds(3))
                            guard !Task.isCancelled else { return }
                            model.status = nil
                        }
                }
            }
            .animation(.default, value: model.status)
    }
}

private struct PrintProblemAlert: ViewModifier {
    let active: Bool
    @EnvironmentObject var model: AppModel

    func body(content: Content) -> some View {
        content.alert("Couldn’t print", isPresented: Binding(
            get: { active && model.errorMessage != nil },
            set: { if !$0, active { model.errorMessage = nil } })) {
                Button("OK") { model.errorMessage = nil }
            } message: {
                Text(model.errorMessage ?? "")
            }
    }
}
