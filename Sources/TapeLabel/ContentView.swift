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
        .navigationTitle($model.design.name)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { model.showPrinterList.toggle() } label: { PrinterStatusLabel() }
                    .popover(isPresented: $model.showPrinterList, arrowEdge: .bottom) { PrinterPopover() }
                    .help("Printer connection")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Stepper(value: $model.copies, in: 1...50) {
                    Text("\(model.copies) \(model.copies == 1 ? "copy" : "copies")").monospacedDigit()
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

// MARK: - First-connection suggestion

/// Offers the one printer nearby to someone who has never connected one. Never connects without the click.
struct ConnectSuggestionBar: View {
    let name: String
    let connect: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "printer").foregroundStyle(.secondary)
            Text("Connect to \(name)?")
            Spacer()
            Button("Not Now", action: dismiss)
            Button("Connect", action: connect).buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.background)
    }
}

// MARK: - Preview

struct LabelPreview: View {
    let result: RenderResult
    let tape: TapeColor
    var selection: Segment.ID? = nil
    /// Called with the Element under a click. Clicks on margins, gaps or empty tape leave the selection alone.
    var select: (Segment.ID) -> Void = { _ in }
    @AppStorage(Prefs.columnsPerMM) private var columnsPerMM = 7.87
    @AppStorage(Prefs.stretch) private var stretch = 2.0

    var body: some View {
        GeometryReader { geo in
            let bm = result.bitmap
            let tapeMM = 12.0
            let rowsPerMM = columnsPerMM / stretch
            let printMM = Double(bm.height) / rowsPerMM
            let lengthMM = Double(bm.width) / columnsPerMM
            // Scale (points per mm) to fit both width and a comfortable height.
            let scale = min(geo.size.width / max(lengthMM, 1), geo.size.height / tapeMM, 14)
            let (r, g, b) = tape.rgb
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(red: r, green: g, blue: b))
                        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    if let img = Self.image(bm) {
                        Image(decorative: img, scale: 1)
                            .resizable()
                            .interpolation(.none)
                            .frame(width: lengthMM * scale, height: printMM * scale)
                    }
                    // Drawn over the preview only: the outline never reaches the printed bitmap.
                    if let span = result.elementColumns.first(where: { $0.id == selection }) {
                        let perColumn = lengthMM * scale / Double(max(bm.width, 1))
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 2]))
                            .frame(width: Double(span.columns.count) * perColumn + 6, height: tapeMM * scale - 4)
                            .position(x: (Double(span.columns.lowerBound) + Double(span.columns.count) / 2) * perColumn,
                                      y: tapeMM * scale / 2)
                            .allowsHitTesting(false)
                    }
                }
                .frame(width: lengthMM * scale, height: tapeMM * scale)
                .contentShape(Rectangle())
                .onTapGesture { location in
                    let column = Int(location.x / (lengthMM * scale) * Double(bm.width))
                    if let id = result.element(atColumn: column) { select(id) }
                }
                Text(String(format: "%.0f mm × 12 mm  ·  %d dots", lengthMM, bm.width))
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minHeight: 140, idealHeight: 200)
    }

    /// Black ink on transparent, so the tape color shows through.
    static func image(_ bm: LabelBitmap) -> CGImage? {
        var rgba = [UInt8](repeating: 0, count: bm.width * bm.height * 4)
        for i in 0..<(bm.width * bm.height) where bm.pixels[i] {
            rgba[i * 4 + 0] = 20; rgba[i * 4 + 1] = 20; rgba[i * 4 + 2] = 22; rgba[i * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: bm.width, height: bm.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bm.width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

// MARK: - Element strip

struct SegmentStrip: View {
    @EnvironmentObject var model: AppModel
    /// The Element a drag is hovering over, where the dragged one will land.
    @State private var dropTarget: Segment.ID?

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.design.segments) { seg in
                        let selected = model.selection == seg.id
                        let targeted = dropTarget == seg.id
                        Button { model.selection = seg.id; model.showInspector = true } label: {
                            Label(seg.summary.isEmpty ? seg.type.title : seg.summary, systemImage: seg.type == .symbol ? seg.symbolName : seg.type.systemImage)
                                .lineLimit(1)
                                .frame(maxWidth: 160)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(selected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 7))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(selected || targeted ? Color.accentColor : .clear,
                                                                                  style: StrokeStyle(lineWidth: 1.5, dash: targeted ? [4, 2] : [])))
                        }
                        .buttonStyle(.plain)
                        .draggable(seg.id.uuidString)
                        .dropDestination(for: String.self) { items, _ in
                            guard let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                            return model.moveElement(dragged, to: seg.id)
                        } isTargeted: { over in
                            if over { dropTarget = seg.id } else if dropTarget == seg.id { dropTarget = nil }
                        }
                        .contextMenu {
                            Button("Duplicate") { model.selection = seg.id; model.duplicateSelected() }
                            Button("Move Left") { model.selection = seg.id; model.moveSelected(by: -1) }
                            Button("Move Right") { model.selection = seg.id; model.moveSelected(by: 1) }
                            Divider()
                            Button("Delete", role: .destructive) { model.selection = seg.id; model.removeSelected() }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            Menu {
                ForEach(SegmentType.allCases) { t in
                    Button { model.add(t) } label: { Label(t.title, systemImage: t.systemImage) }
                }
            } label: {
                Label("Add", systemImage: "plus")
            }
            .fixedSize()
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}

// MARK: - Label-wide settings

struct LabelSettingsForm: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section("Label") {
                Picker("Length", selection: $model.design.lengthMode) {
                    Text("Fit to content").tag(LengthMode.auto)
                    Text("Fixed").tag(LengthMode.fixed)
                }
                .pickerStyle(.segmented)
                if model.design.lengthMode == .fixed {
                    LabeledSlider(title: "Fixed length", value: $model.design.fixedLengthMM, range: 10...300, unit: "mm")
                    Picker("Content alignment", selection: $model.design.contentAlignment) {
                        Image(systemName: "text.alignleft").tag(HAlign.leading)
                        Image(systemName: "text.aligncenter").tag(HAlign.center)
                        Image(systemName: "text.alignright").tag(HAlign.trailing)
                    }
                    .pickerStyle(.segmented)
                }
                LabeledSlider(title: "Margins", value: $model.design.marginMM, range: 0...20, unit: "mm")
                LabeledSlider(title: "Element spacing", value: $model.design.segmentSpacingMM, range: 0...15, unit: "mm")
            }
            Section("Style") {
                Picker("Frame", selection: $model.design.frame) {
                    ForEach(FrameStyle.allCases) { Text($0.title).tag($0) }
                }
                Toggle("White on black", isOn: $model.design.invert)
                Toggle("Mirror (for reading through clear tape)", isOn: $model.design.mirror)
                Picker("Tape (preview)", selection: $model.design.tape) {
                    ForEach(TapeColor.allCases) { Text($0.title).tag($0) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit = ""
    var step: Double = 1

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: range, step: step)
                Text("\(value, specifier: step < 1 ? "%.1f" : "%.0f") \(unit)")
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
