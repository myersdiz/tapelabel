import LetraTagKit
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import PhotosUI
import UIKit
#endif

struct SegmentInspector: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        if let seg = model.design.segments.first(where: { $0.id == model.selection }) {
            SegmentEditor(segment: binding(for: seg))
                .id(seg.id)
        } else {
            ContentUnavailableView("No Element Selected", systemImage: "square.dashed",
                                   description: Text("Select an element below the preview, or add one with ＋."))
        }
    }
}

private extension SegmentInspector {
    /// Finds the Element by id each time, so a late edit (a photo still loading, a text box losing the cursor)
    /// can't reach a different Element or one that was deleted.
    func binding(for seg: Segment) -> Binding<Segment> {
        Binding(
            get: { model.design.segments.first { $0.id == seg.id } ?? seg },
            set: { new in
                guard let i = model.design.segments.firstIndex(where: { $0.id == seg.id }) else { return }
                model.design.segments[i] = new
            })
    }
}

struct SegmentEditor: View {
    @Binding var segment: Segment
    @EnvironmentObject var model: AppModel
    @FocusState private var textFocused: Bool

    var body: some View {
        Form {
            Section {
                switch segment.type {
                case .text: textContent
                case .date: dateContent
                case .symbol: symbolContent
                case .qrCode: qrContent
                case .barcode: barcodeContent
                case .image: imageContent
                case .spacer:
                    LabeledSlider(title: "Width", value: $segment.widthMM, range: 1...60, unit: "mm")
                }
            } header: {
                Label(segment.type.title, systemImage: segment.type.systemImage)
            }

            if segment.type == .text || segment.type == .date {
                fontSection
            }

            Section {
                if segment.type == .symbol {
                    Toggle("Bold weight", isOn: $segment.bold)
                }
                Toggle("White on black", isOn: $segment.inverted)
                HStack {
                    Button { model.moveSelected(by: -1) } label: { Image(systemName: "arrow.left") }.help("Move left (⌘[)")
                    Button { model.moveSelected(by: 1) } label: { Image(systemName: "arrow.right") }.help("Move right (⌘])")
                    Spacer()
                    Button("Duplicate") { model.duplicateSelected() }
                    Button("Delete", role: .destructive) { model.removeSelected() }
                }
                .separateRowButtons()
            }
        }
        .formStyle(.grouped)
        .task {
            // A Text Element that was just added: put the cursor in it with the placeholder selected,
            // so typing replaces it.
            guard model.focusTextOf == segment.id else { return }
            model.focusTextOf = nil
            textFocused = true
            try? await Task.sleep(for: .milliseconds(50))
            PlatformActions.selectAllText()
        }
    }

    // MARK: Text

    private var textContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEditor(text: $segment.text)
                .focused($textFocused)
                .font(.body)
                .frame(minHeight: 60, maxHeight: 120)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(Color.textBoxBackground, in: RoundedRectangle(cornerRadius: 6))
            HStack {
                Text("Press Return for a new line (up to 3 fit).").font(.caption).foregroundStyle(.secondary)
                #if os(macOS)
                Spacer()
                Button { NSApp.orderFrontCharacterPalette(nil) } label: { Image(systemName: "face.smiling") }
                    .help("Emoji & Symbols. Emoji print as dotted shading.")
                #endif
            }
        }
    }

    private var fontSection: some View {
        Section("Font") {
            FontFamilyPicker(family: $segment.fontFamily)
            Toggle("Auto size to tape", isOn: Binding(
                get: { segment.fontSize <= 0 },
                set: { segment.fontSize = $0 ? 0 : Prefs.render.dots(fromPoints: 14) }))
            if segment.fontSize > 0 {
                LabeledSlider(title: "Size", value: pointSize, range: 3...29, unit: "pt")
            }
            HStack(spacing: 4) {
                StyleToggle(on: $segment.bold, symbol: "bold", help: "Bold")
                StyleToggle(on: $segment.italic, symbol: "italic", help: "Italic")
                Group {
                    StyleToggle(on: $segment.underline, symbol: "underline", help: "Underline")
                    StyleToggle(on: $segment.strikethrough, symbol: "strikethrough", help: "Strikethrough")
                }
                .disabled(segment.isVertical)   // Vertical letters are turned, so a line would cross them.
                Spacer()
                Picker("", selection: $segment.alignment) {
                    Image(systemName: "text.alignleft").tag(HAlign.leading)
                    Image(systemName: "text.aligncenter").tag(HAlign.center)
                    Image(systemName: "text.alignright").tag(HAlign.trailing)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Line alignment")
            }
            HStack(spacing: 4) {
                Toggle("Outline", isOn: $segment.isOutline).help("Hollow letters: only their edges print")
                Toggle("Shadow", isOn: $segment.isShadow).help("A shadow below and to the right of the letters")
                Toggle("Vertical", isOn: $segment.isVertical)
                    .help("Letters turned to read top to bottom when the label hangs with its start at the top")
            }
            .toggleStyle(.button)
            LabeledSlider(title: "Letter spacing", value: $segment.letterSpacing, range: -2...10, step: 0.5)
        }
    }

    /// The font size in points. It's stored in head rows, so saved labels keep their exact size
    /// until the slider is moved.
    private var pointSize: Binding<Double> {
        let render = Prefs.render
        return Binding(
            get: { render.points(fromDots: segment.fontSize) },
            set: { segment.fontSize = render.dots(fromPoints: $0) })
    }

    // MARK: Date

    private static let dateFormats: [(String, String)] = [
        ("Dec 12, 2026", "MMM d, yyyy"), ("2026-12-12", "yyyy-MM-dd"), ("12/12/2026", "MM/dd/yyyy"),
        ("12/12/26", "MM/dd/yy"), ("12.12.2026", "dd.MM.yyyy"), ("Saturday", "EEEE"),
        ("Saturday, Dec 12", "EEEE, MMM d"), ("14:30", "HH:mm"), ("2:30 PM", "h:mm a"),
        ("Dec 12, 2:30 PM", "MMM d, h:mm a"),
    ]

    private var dateContent: some View {
        Group {
            Picker("Format", selection: $segment.dateFormat) {
                ForEach(Self.dateFormats, id: \.1) { f in
                    Text(Self.preview(f.1)).tag(f.1)
                }
                if !Self.dateFormats.contains(where: { $0.1 == segment.dateFormat }) {
                    Text("Custom").tag(segment.dateFormat)
                }
            }
            TextField("Custom format", text: $segment.dateFormat)
                .exactInput()
                .help("Unicode date pattern, e.g. “'Best before' MMM d”")
            Stepper(value: $segment.dateOffsetDays, in: -3650...3650) {
                LabeledContent("Offset") {
                    Text(segment.dateOffsetDays == 0 ? "Today" : "\(segment.dateOffsetDays > 0 ? "+" : "")\(segment.dateOffsetDays) days")
                        .monospacedDigit()
                }
            }
            .help("e.g. +7 for a “use by” date a week from now")
            Text("Printed: \(Self.preview(segment.dateFormat, offset: segment.dateOffsetDays))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private static func preview(_ format: String, offset: Int = 0) -> String {
        let f = DateFormatter()
        f.dateFormat = format
        return f.string(from: Date().addingTimeInterval(Double(offset) * 86_400))
    }

    // MARK: Symbol

    @State private var symbolSearch = ""

    private var symbolContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search symbols", text: $symbolSearch)
                .exactInput()
                .textFieldStyle(.roundedBorder)
            let found = SymbolCatalog.search(symbolSearch)
            if found.isEmpty {
                Text("No symbols match. Type any SF Symbol name below.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(found) { category in
                Text(category.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                    ForEach(category.symbols, id: \.self) { name in
                        Button { segment.symbolName = name } label: {
                            symbolImage(name)
                                .font(.title3)
                                .frame(width: 32, height: 28)
                                .background(segment.symbolName == name ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                        .help(SymbolCatalog.friendlyName(name))
                    }
                }
            }
            LabeledContent("Selected", value: SymbolCatalog.friendlyName(segment.symbolName))
            TextField("SF Symbol name", text: $segment.symbolName)
                .exactInput()
            Text("Any SF Symbols name works. Browse them in Apple’s SF Symbols app.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// A grid button's picture: TapeLabel's own symbols come from the kit's asset catalog, the rest from SF Symbols.
    private func symbolImage(_ name: String) -> Image {
        if SymbolCatalog.bundled.contains(name), let bundle = SymbolCatalog.resourceBundle {
            return Image(name, bundle: bundle)
        }
        return Image(systemName: name)
    }

    // MARK: QR / barcode

    @State private var wifiSSID = ""
    @State private var wifiPassword = ""

    private var qrContent: some View {
        Group {
            TextField("Content", text: $segment.payload, axis: .vertical)
                .exactInput()
                .lineLimit(1...4)
            Text("12 mm tape fits only the smallest QR codes (about 17 characters at most). Short URLs work best.")
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Wi-Fi network") {
                TextField("Network name", text: $wifiSSID)
                    .exactInput()
                SecureField("Password", text: $wifiPassword)
                Button("Use") {
                    func esc(_ s: String) -> String { s.replacingOccurrences(of: #"([\\;,:"])"#, with: #"\\$1"#, options: .regularExpression) }
                    segment.payload = "WIFI:T:WPA;S:\(esc(wifiSSID));P:\(esc(wifiPassword));;"
                }
                .disabled(wifiSSID.isEmpty)
            }
        }
    }

    private var barcodeContent: some View {
        Group {
            TextField("Content (Code 128)", text: $segment.payload)
                .exactInput()
            Stepper(value: $segment.moduleWidth, in: 1...6) {
                LabeledContent("Bar width") { Text("\(segment.moduleWidth) dots").monospacedDigit() }
            }
            Text("Wider bars scan more reliably but make the label longer.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Image

    @State private var importing = false

    private var imageContent: some View {
        Group {
            #if os(macOS)
            HStack {
                if let data = segment.imageData, let img = NSImage(data: data) {
                    Image(nsImage: img).resizable().scaledToFit().frame(height: 48)
                }
                Spacer()
                Button(segment.imageData == nil ? "Choose Image…" : "Replace…") { importing = true }
                Button("Paste") {
                    if let img = NSImage(pasteboard: .general), let tiff = img.tiffRepresentation,
                       let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                        segment.imageData = png
                    }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                segment.imageData = Self.read(url)
            }
            #else
            phoneImageButtons
            #endif
            Toggle("Dither (photos)", isOn: $segment.dither)
            if !segment.dither {
                LabeledSlider(title: "Threshold", value: $segment.threshold, range: 0.05...0.95, step: 0.05)
            }
            Text("Images are scaled to the tape height (about 30 dots), so simple, high-contrast logos work best.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private static func read(_ url: URL) -> Data? {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    #if os(iOS)
    @State private var photo: PhotosPickerItem?
    @State private var imageProblem = false

    @ViewBuilder
    private var phoneImageButtons: some View {
        if let data = segment.imageData, let img = UIImage(data: data) {
            Image(uiImage: img).resizable().scaledToFit().frame(height: 64).frame(maxWidth: .infinity)
        }
        PhotosPicker(selection: $photo, matching: .images) { Label("Choose Photo…", systemImage: "photo") }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                photo = nil
                Task { usePicture(try? await item.loadTransferable(type: Data.self)) }
            }
        Button { importing = true } label: { Label("Choose File…", systemImage: "folder") }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                usePicture(Self.read(url))
            }
        Button { usePicture(UIPasteboard.general.image?.pngData()) } label: { Label("Paste", systemImage: "doc.on.clipboard") }
            .alert("No picture there", isPresented: $imageProblem) {} message: {
                Text("TapeLabel couldn’t find a picture it can read.")
            }
    }

    private func usePicture(_ data: Data?) {
        if let small = data.flatMap(Self.shrunk) { segment.imageData = small } else { imageProblem = true }
    }

    /// Photos are far larger than the 30 dots that print, and the image is kept inside the label library,
    /// so it's stored upright and no taller than 480 pixels.
    private static func shrunk(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let pixels = image.size.height * image.scale
        let scale = min(1, 480 / pixels) * image.scale
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.pngData()
    }
    #endif
}

struct StyleToggle: View {
    @Binding var on: Bool
    let symbol: String
    let help: String

    var body: some View {
        Toggle(isOn: $on) { Image(systemName: symbol).frame(width: 18) }
            .toggleStyle(.button)
            .help(help)
    }
}

struct FontFamilyPicker: View {
    @Binding var family: String
    #if os(macOS)
    private static let families = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }
    #else
    private static let families = UIFont.familyNames.sorted()
    #endif
    private static let favorites = ["Helvetica Neue", "SF Pro", "Avenir Next", "Futura", "Gill Sans", "Menlo",
                                    "Chalkboard SE", "Marker Felt", "American Typewriter", "Georgia", "Impact", "Arial Rounded MT Bold"]

    var body: some View {
        Picker("Typeface", selection: $family) {
            Section("Favorites") {
                ForEach(Self.favorites.filter { Self.families.contains($0) }, id: \.self) { f in
                    Text(f).font(.custom(f, size: 13)).tag(f)
                }
            }
            Section("All Fonts") {
                ForEach(Self.families, id: \.self) { f in Text(f).tag(f) }
            }
            #if os(iOS)
            // A label from a Mac can use a font this iPhone lacks; it prints in the system font.
            if !Self.families.contains(family) { Text("\(family) (not on this iPhone)").tag(family) }
            #endif
        }
        #if os(iOS)
        .pickerStyle(.navigationLink)
        #endif
    }
}
