import LetraTagKit
import SwiftUI
import UIKit

/// The preview, the strip of Elements, and the settings for the selected Element or the whole Label.
struct EditorScreen: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager
    // Observed so the preview re-renders when calibration changes.
    @AppStorage(Prefs.printableRows) private var printableRows = 30
    @AppStorage(Prefs.columnsPerMM) private var columnsPerMM = 7.87
    @AppStorage(Prefs.stretch) private var stretch = 2.0
    @State private var typing = false

    var body: some View {
        let result = model.render()
        VStack(spacing: 0) {
            if let suggestion = printer.suggestedFirstPrinter, !model.connectSuggestionDismissed, !typing {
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
            .frame(height: typing ? 80 : 130)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemBackground))
            if !result.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(result.warnings, id: \.self) { w in
                        Label(w, systemImage: "exclamationmark.triangle.fill")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 6)
            }
            Divider()
            SegmentStrip()
            Picker("Settings for", selection: $model.showInspector) {
                Text("Element").tag(true)
                Text("Whole Label").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16).padding(.bottom, 8)
            Divider()
            Group {
                if model.showInspector { SegmentInspector() } else { LabelSettingsForm() }
            }
            .frame(maxHeight: .infinity)
            .scrollDismissesKeyboard(.interactively)
            // No room for it above the keyboard.
            if !typing { PrintBar() }
        }
        .navigationTitle(model.design.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { model.undo() } label: { Label(model.undoMenuTitle, systemImage: "arrow.uturn.backward") }
                    .disabled(model.undoHistory.undoName == nil)
                Button { model.redo() } label: { Label(model.redoMenuTitle, systemImage: "arrow.uturn.forward") }
                    .disabled(model.undoHistory.redoName == nil)
                Menu {
                    Button("New Label", systemImage: "square.and.pencil") { model.newLabel() }
                    Button("Duplicate Label", systemImage: "plus.square.on.square") { model.duplicateLabel() }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
        .onChange(of: model.selection) { model.showInspector = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation { typing = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation { typing = false }
        }
    }
}

/// The printer, the number of copies and the Print button, always in reach at the bottom.
private struct PrintBar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager

    var body: some View {
        VStack(spacing: 8) {
            Divider()
            HStack {
                Button { model.showPrinterList = true } label: { PrinterStatusLabel().font(.subheadline) }
                    .foregroundStyle(.primary)
                    .accessibilityHint("Shows nearby printers")
                Spacer()
                Text("\(model.copies) \(model.copies == 1 ? "copy" : "copies")").font(.subheadline).monospacedDigit()
                    .accessibilityHidden(true)
                Stepper("Copies", value: $model.copies, in: 1...50).labelsHidden()
                    .accessibilityValue("\(model.copies)")
            }
            .padding(.horizontal, 16)
            Button { model.printOrConnect() } label: {
                Group {
                    if printer.isPrinting {
                        ProgressView(value: printer.progress)
                    } else if printer.isConnected {
                        Label("Print", systemImage: "printer.fill")
                    } else {
                        Label("Connect Printer…", systemImage: "printer")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .disabled(printer.isPrinting)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .background(.background)
    }
}
