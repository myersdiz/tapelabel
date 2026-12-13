import LetraTagKit
import SwiftUI

// MARK: - Library sidebar

struct LibrarySidebar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: LabelStore
    @State private var search = ""
    /// The label in My Labels being renamed in place, and the name typed so far.
    @State private var renaming: LabelDesign.ID?
    @State private var draftName = ""
    @FocusState private var nameFieldFocused: Bool

    private func matches(_ d: LabelDesign) -> Bool {
        search.isEmpty || d.displayName.localizedCaseInsensitiveContains(search)
            || d.segments.contains {
                $0.displaySummary.localizedCaseInsensitiveContains(search) || $0.summary.localizedCaseInsensitiveContains(search)
            }
    }

    var body: some View {
        List {
            Section("My Labels") {
                if store.saved.isEmpty {
                    Text("Labels you make or change are kept here.").foregroundStyle(.secondary).font(.callout)
                }
                ForEach(store.saved.filter(matches)) { d in
                    row(d, icon: "bookmark")
                        .contextMenu {
                            Button("Rename") { startRenaming(d) }
                            Button("Open a Copy") { model.open(d, asCopy: true) }
                            Button("Delete", role: .destructive) { model.deleteLabel(d.id) }
                        }
                }
            }
            Section("Recently Printed") {
                ForEach(store.history.filter(matches)) { d in
                    row(d, icon: "clock")
                        .contextMenu {
                            Button("Remove from Recently Printed") { store.removeFromHistory(d.id) }
                            Button("Clear Recently Printed", role: .destructive) { store.clearHistory() }
                        }
                }
            }
            Section("Templates") {
                ForEach(LabelDesign.templates.filter(matches)) { d in
                    Button { model.open(d, asCopy: true) } label: {
                        Label(d.name, systemImage: "square.on.square.dashed")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            TapeLabelLogo()
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .searchable(text: $search, placement: .sidebar, prompt: "Search labels")
        .toolbar {
            ToolbarItem {
                Button { model.newLabel() } label: { Label("New Label", systemImage: "square.and.pencil") }
                    .help("New label (⌘N)")
            }
        }
    }

    private func startRenaming(_ d: LabelDesign) {
        draftName = d.followsText ? "" : d.name
        renaming = d.id
        // The field appears on the next update; focus it once it's there.
        DispatchQueue.main.async { nameFieldFocused = true }
    }

    private func finishRenaming() {
        guard let id = renaming else { return }
        renaming = nil
        model.renameLabel(id, to: draftName.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @ViewBuilder
    private func row(_ d: LabelDesign, icon: String) -> some View {
        // Only My Labels rows are renamed in place. A Recently Printed entry shares its label's id,
        // so matching on the id alone would turn that row into a second name field.
        if icon == "bookmark" && renaming == d.id {
            Label {
                TextField("Name", text: $draftName, prompt: Text(d.displayName))
                    .focused($nameFieldFocused)
                    .onSubmit(finishRenaming)
                    .onExitCommand { renaming = nil }
                    .onChange(of: nameFieldFocused) { _, focused in if !focused { finishRenaming() } }
            } icon: {
                Image(systemName: icon)
            }
        } else {
            rowButton(d, icon: icon)
        }
    }

    private func rowButton(_ d: LabelDesign, icon: String) -> some View {
        Button { icon == "clock" ? model.openFromHistory(d) : model.open(d) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Label(d.displayName, systemImage: icon)
                    .fontWeight(model.design.id == d.id ? .semibold : .regular)
                Text(d.segments.map(\.displaySummary).joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.leading, 24)
            }
        }
        .buttonStyle(.plain)
    }
}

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
                Text("Allow TapeLabel in System Settings › Privacy & Security › Bluetooth.")
                    .font(.callout).foregroundStyle(.red)
            }
            DisclosureGroup("Log") { LogView().frame(height: 160) }
        }
        .padding()
        .frame(width: 360)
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
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Settings (calibration)

struct SettingsView: View {
    private enum Tab: Hashable { case general, calibration }
    /// Always opens on General, so calibration options only show when someone goes looking for them.
    @State private var tab = Tab.general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(Tab.general)
            CalibrationSettings()
                .tabItem { Label("Printer Calibration", systemImage: "slider.horizontal.3") }
                .tag(Tab.calibration)
        }
    }
}

/// Options an everyday user might change.
struct GeneralSettings: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var printer: PrinterManager

    var body: some View {
        Form {
            Section("Test pattern") {
                Text("Print the test pattern to check your printer. The arrow should point to the top edge of the tape, the text should read left to right, and the whole box should be visible. If it isn’t, see Printer Calibration.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Print Test Pattern") { model.printTestPattern() }
                    .disabled(!printer.isConnected || printer.isPrinting)
                if !printer.isConnected {
                    Text("Connect a printer first.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 220)
    }
}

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
                .help("500-byte chunks become multi-part long writes on macOS; if labels print twice, use “Fit one Bluetooth packet”.")
                Toggle("Skip chunk index 27 (as the vendor app does)", isOn: $skipChunk27)
                LabeledSlider(title: "Status timeout", value: $resultTimeout, range: 5...120, unit: "s")
                Toggle("Verbose log", isOn: $verbose)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 620)
    }
}
