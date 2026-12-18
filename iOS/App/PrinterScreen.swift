import LetraTagKit
import SwiftUI
import UIKit

/// The printer list and log, plus what the Mac app keeps in its Settings window.
struct PrinterScreen: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PrinterPopover()
                        .buttonStyle(.bordered)
                    if printer.state == .unauthorized {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.horizontal)
                    }
                    Divider().padding()
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Test pattern").font(.headline)
                        Text("Print the test pattern to check your printer. The arrow should point to the top edge of the tape, the text should read left to right, and the whole box should be visible. If it isn’t, see Printer Calibration.")
                            .font(.callout).foregroundStyle(.secondary)
                        Button("Print Test Pattern") { model.printTestPattern() }
                            .buttonStyle(.bordered)
                            .disabled(!printer.isConnected || printer.isPrinting)
                        NavigationLink {
                            CalibrationSettings()
                                .navigationTitle("Printer Calibration")
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Label("Printer Calibration", systemImage: "slider.horizontal.3")
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom)
            }
            .navigationTitle("Printer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .statusMessage()
        .printProblemAlert()
    }
}
