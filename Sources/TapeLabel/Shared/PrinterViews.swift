import LetraTagKit
import SwiftUI

// MARK: - Printer status & popover

struct PrinterStatusLabel: View {
    @EnvironmentObject var printer: PrinterManager

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).lineLimit(1)
        }
    }

    private var color: Color {
        switch printer.state {
        case .connected: .green
        case .printing: .blue
        case .connecting, .scanning: .yellow
        default: .red
        }
    }

    private var text: String {
        switch printer.state {
        case .bluetoothOff: "Bluetooth off"
        case .unauthorized: "No Bluetooth permission"
        case .idle: "No printer"
        case .scanning: "Searching…"
        case .connecting: "Connecting…"
        case .connected: printer.connectedName ?? "Connected"
        case .printing(let c, let n): n > 1 ? "Printing \(c)/\(n)…" : "Printing…"
        }
    }
}

struct PrinterPopover: View {
    @EnvironmentObject var printer: PrinterManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PrinterStatusLabel().font(.headline)
                Spacer()
                if printer.isConnected {
                    Button("Disconnect") { printer.disconnect() }
                }
            }
            Divider()
            HStack {
                Text("Nearby printers").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if printer.state == .scanning { ProgressView().controlSize(.small) }
                Button("Scan") { printer.startScan() }
                    .disabled(printer.state == .bluetoothOff || printer.state == .unauthorized)
            }
            if printer.discovered.isEmpty {
                Text("Turn the printer on and close its lid. It shows up here as “Letratag …”.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(printer.discovered) { d in
                HStack {
                    Image(systemName: "printer")
                    VStack(alignment: .leading) {
                        Text(d.name)
                        Text("Signal \(d.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if printer.connectedName != nil && printer.isConnected && printer.connectedName == d.name {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Connect") { printer.connect(d.id) }
                    }
                }
            }
            if printer.state == .unauthorized {
                Text("Allow TapeLabel in \(PrinterManager.settingsPath).")
                    .font(.callout).foregroundStyle(.red)
            }
            DisclosureGroup("Log") { LogView().frame(height: 160) }
        }
        .padding()
        #if os(macOS)
        .frame(width: 360)
        #endif
        .onAppear {
            // Opened to connect: look for printers straight away instead of waiting for Scan.
            if !printer.isConnected, printer.state != .connecting, printer.discovered.isEmpty { printer.startScan() }
        }
    }
}

struct LogView: View {
    @EnvironmentObject var printer: PrinterManager

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(printer.log) { line in
                        Text("\(line.date.formatted(date: .omitted, time: .standard))  \(line.text)")
                            .font(.system(size: 10, design: .monospaced))
                            .textSelection(.enabled)
                            .id(line.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: printer.log.count) {
                if let last = printer.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        .padding(6)
        .background(Color.textBoxBackground, in: RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Calibration

/// Everything that comes from reverse-engineering the printer's Bluetooth commands.
struct CalibrationSettings: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager

    @AppStorage(Prefs.printableRows) private var printableRows = 30
    @AppStorage(Prefs.columnsPerMM) private var columnsPerMM = 7.87
    @AppStorage(Prefs.stretch) private var stretch = 2.0
    @AppStorage(Prefs.flipVertical) private var flipVertical = true
    @AppStorage(Prefs.rowOffset) private var rowOffset = 1
    @AppStorage(Prefs.skipChunk27) private var skipChunk27 = true
    @AppStorage(Prefs.writeMode) private var writeMode = "auto"
    @AppStorage(Prefs.resultTimeoutKey) private var resultTimeout = 30.0
    @AppStorage(Prefs.verbose) private var verbose = false
    @AppStorage(Prefs.chunkMode) private var chunkMode = "fitPacket"

    var body: some View {
        Form {
            Section {
                Label("Most people never need to change these.", systemImage: "info.circle")
                    .font(.callout.weight(.medium))
                Text("DYMO doesn’t publish this printer’s protocol, so these settings come from community reverse-engineering. Change them only if the test pattern prints wrongly.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Print Test Pattern") { model.printTestPattern() }
                        .disabled(!printer.isConnected || printer.isPrinting)
                    Spacer()
                    Button("Restore Defaults") {
                        for k in Prefs.calibrationKeys { UserDefaults.standard.removeObject(forKey: k) }
                    }
                    .help("Resets the printer calibration settings on this tab")
                }
                .separateRowButtons()
            }
            Section("Geometry") {
                Stepper("Printable rows: \(printableRows)", value: $printableRows, in: 16...32)
                LabeledSlider(title: "Feed dots per mm", value: $columnsPerMM, range: 3...16, step: 0.01)
                LabeledSlider(title: "Dot aspect (stretch)", value: $stretch, range: 0.5...4, step: 0.1)
            }
            Section("Bit layout") {
                Toggle("Flip vertically (upside-down output)", isOn: $flipVertical)
                Stepper("Row offset: \(rowOffset)", value: $rowOffset, in: -4...4)
            }
            Section("Transport") {
                Picker("Write mode", selection: $writeMode) {
                    Text("Automatic").tag("auto")
                    Text("With response").tag("withResponse")
                    Text("Without response").tag("withoutResponse")
                }
                Picker("Chunk size", selection: $chunkMode) {
                    Text("Fit one Bluetooth packet").tag("fitPacket")
                    Text("500 bytes (reference code)").tag("legacy500")
                }
                .help("500-byte chunks become multi-part long writes; if labels print twice, use “Fit one Bluetooth packet”.")
                Toggle("Skip chunk index 27 (as the vendor app does)", isOn: $skipChunk27)
                LabeledSlider(title: "Status timeout", value: $resultTimeout, range: 5...120, unit: "s")
                Toggle("Verbose log", isOn: $verbose)
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        .frame(width: 480, height: 620)
        #endif
    }
}
