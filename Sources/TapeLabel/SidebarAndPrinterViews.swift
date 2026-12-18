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
