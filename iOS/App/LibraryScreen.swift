import LetraTagKit
import SwiftUI

/// My Labels, Recently Printed and Templates: the Mac app's sidebar as a screen.
struct LibraryScreen: View {
    @Binding var editing: Bool
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: LabelStore
    @State private var search = ""
    @State private var renaming: LabelDesign?
    @State private var draftName = ""
    /// Offers Undo after a deletion, until something else is opened.
    @State private var justDeleted = false

    private func matches(_ d: LabelDesign) -> Bool {
        search.isEmpty || d.displayName.localizedCaseInsensitiveContains(search)
            || d.segments.contains {
                $0.displaySummary.localizedCaseInsensitiveContains(search) || $0.summary.localizedCaseInsensitiveContains(search)
            }
    }

    var body: some View {
        let saved = store.saved.filter(matches)
        let printed = store.history.filter(matches)
        let templates = LabelDesign.templates.filter(matches)
        List {
            if search.isEmpty || !saved.isEmpty {
                Section("My Labels") {
                    if store.saved.isEmpty {
                        Text("Labels you make or change are kept here.").foregroundStyle(.secondary).font(.callout)
                    }
                    ForEach(saved) { d in
                        LabelRow(design: d) { edit { model.open(d) } }
                            .swipeActions {
                                Button("Delete", role: .destructive) { delete(d) }
                                Button("Rename") { startRenaming(d) }.tint(.blue)
                            }
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { startRenaming(d) }
                                Button("Open a Copy", systemImage: "plus.square.on.square") { edit { model.open(d, asCopy: true) } }
                                Button("Delete", systemImage: "trash", role: .destructive) { delete(d) }
                            }
                    }
                }
            }
            if !printed.isEmpty {
                Section("Recently Printed") {
                    ForEach(printed) { d in
                        LabelRow(design: d) { edit { model.openFromHistory(d) } }
                            .swipeActions {
                                Button("Remove", role: .destructive) { store.removeFromHistory(d.id) }
                            }
                            .contextMenu {
                                Button("Remove from Recently Printed", systemImage: "minus.circle") { store.removeFromHistory(d.id) }
                                Button("Clear Recently Printed", systemImage: "trash", role: .destructive) { store.clearHistory() }
                            }
                    }
                }
            }
            if !templates.isEmpty {
                Section("Templates") {
                    ForEach(templates) { d in
                        LabelRow(design: d) { edit { model.open(d, asCopy: true) } }
                    }
                }
            }
        }
        .overlay {
            if !search.isEmpty, saved.isEmpty, printed.isEmpty, templates.isEmpty { ContentUnavailableView.search(text: search) }
        }
        .searchable(text: $search, prompt: "Search labels")
        .navigationTitle("TapeLabel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { TapeLabelLogo(height: 28) }
            ToolbarItem(placement: .topBarLeading) {
                Button { model.showPrinterList = true } label: { Label("Printer", systemImage: "printer") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { edit { model.newLabel() } } label: { Label("New Label", systemImage: "square.and.pencil") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if justDeleted, model.undoHistory.undoName == "Delete Label" {
                HStack {
                    Text("Label deleted")
                    Spacer()
                    Button("Undo") { model.undo(); justDeleted = false }.fontWeight(.semibold)
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal)
            }
        }
        .alert("Rename Label", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { d in
            TextField(d.displayName, text: $draftName)
            Button("Rename") { model.renameLabel(d.id, to: draftName.trimmingCharacters(in: .whitespacesAndNewlines)) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Leave it empty to name the label after its text.")
        }
    }

    private func edit(_ open: () -> Void) {
        open()
        justDeleted = false
        model.showInspector = true
        editing = true
    }

    private func delete(_ d: LabelDesign) {
        model.deleteLabel(d.id)
        withAnimation { justDeleted = true }
    }

    private func startRenaming(_ d: LabelDesign) {
        draftName = d.followsText ? "" : d.name
        renaming = d
    }
}

/// A label's name over a small picture of it.
private struct LabelRow: View {
    let design: LabelDesign
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                Text(design.displayName).lineLimit(1)
                LabelThumbnail(design: design)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(design.displayName)
        .accessibilityValue(design.segments.map(\.displaySummary).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

private struct LabelThumbnail: View {
    let design: LabelDesign
    /// Kept until the label changes, so scrolling and searching don't draw every label again.
    @State private var picture: (image: CGImage, aspect: Double)?

    var body: some View {
        let (r, g, b) = design.tape.rgb
        ZStack {
            if let picture {
                Image(decorative: picture.image, scale: 1)
                    .resizable()
                    .aspectRatio(picture.aspect, contentMode: .fit)
                    .padding(.vertical, 3)
                    .background(Color(red: r, green: g, blue: b), in: RoundedRectangle(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.15), lineWidth: 0.5))
            }
        }
        .frame(height: 32, alignment: .leading)
        .task(id: design) {
            let render = Prefs.render
            let bitmap = LabelRenderer.render(design, settings: render).bitmap
            picture = LabelPreview.image(bitmap).map { ($0, Double(bitmap.width) / Double(bitmap.height) / render.stretch) }
        }
    }
}
