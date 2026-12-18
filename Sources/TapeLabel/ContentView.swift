import LetraTagKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager
    @EnvironmentObject var store: LabelStore
    // Observed so the preview re-renders when calibration changes in Settings.
    @AppStorage(Prefs.printableRows) private var printableRows = 30
    @AppStorage(Prefs.columnsPerMM) private var columnsPerMM = 7.87
    @AppStorage(Prefs.stretch) private var stretch = 2.0

    var body: some View {
        let result = model.render()
        NavigationSplitView {
            LibrarySidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
        } detail: {
            VStack(spacing: 0) {
                if let suggestion = printer.suggestedFirstPrinter, !model.connectSuggestionDismissed {
                    ConnectSuggestionBar(name: suggestion.name) {
                        printer.connect(suggestion.id)
                    } dismiss: {
                        model.connectSuggestionDismissed = true
                    }
                    Divider()
                }
                LabelPreview(result: result, tape: model.design.tape, selection: model.selection) { id in
                    model.selection = id
                    model.showInspector = true
                }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: .infinity)
                    .background(.background.secondary)
                if !result.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(result.warnings, id: \.self) { w in
                            Label(w, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .font(.callout)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                Divider()
                SegmentStrip()
                Divider()
                LabelSettingsForm()
            }
            .inspector(isPresented: $model.showInspector) {
                SegmentInspector()
                    .inspectorColumnWidth(min: 260, ideal: 300, max: 400)
            }
        }
        .navigationTitle(WindowTitle.text(name: model.design.displayName, isNew: !store.library.contains(model.design.id)))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { model.showPrinterList.toggle() } label: { PrinterStatusLabel() }
                    .popover(isPresented: $model.showPrinterList, arrowEdge: .bottom) { PrinterPopover() }
                    .help("Printer connection")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                // A toolbar hides a Stepper's own label, so the count is shown beside it.
                HStack(spacing: 4) {
                    Text("\(model.copies) \(model.copies == 1 ? "copy" : "copies")").monospacedDigit()
                    Stepper("Copies", value: $model.copies, in: 1...50).labelsHidden()
                }
                .help("Number of copies")
                Button { model.printOrConnect() } label: {
                    if printer.isPrinting {
                        ProgressView(value: printer.progress).frame(width: 60)
                    } else if printer.isConnected {
                        Label("Print", systemImage: "printer.fill")
                    } else {
                        Label("Connect Printer…", systemImage: "printer")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(printer.isPrinting)
                .help(printer.isConnected ? "Print label (⌘P)" : "Choose a printer to connect to (⌘P)")
                Button { model.showInspector.toggle() } label: { Label("Inspector", systemImage: "sidebar.right") }
            }
        }
        .alert("Problem with My Labels", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") { store.problem = nil }
        } message: {
            Text(store.problem ?? "")
        }
        .alert("Couldn’t print", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .overlay(alignment: .bottom) {
            if let s = model.status {
                Text(s)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: s) {
                        try? await Task.sleep(for: .seconds(3))
                        withAnimation { model.status = nil }
                    }
            }
        }
        .animation(.default, value: model.status)
    }
}
