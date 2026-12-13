import Foundation

public enum SegmentType: String, Codable, CaseIterable, Identifiable, Sendable {
    case text, symbol, date, qrCode, barcode, image, spacer
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .text: "Text"
        case .symbol: "Symbol"
        case .date: "Date / Time"
        case .qrCode: "QR Code"
        case .barcode: "Barcode"
        case .image: "Image"
        case .spacer: "Space"
        }
    }

    public var systemImage: String {
        switch self {
        case .text: "textformat"
        case .symbol: "star.square"
        case .date: "calendar"
        case .qrCode: "qrcode"
        case .barcode: "barcode"
        case .image: "photo"
        case .spacer: "arrow.left.and.right"
        }
    }
}

public enum HAlign: String, Codable, CaseIterable, Identifiable, Sendable {
    case leading, center, trailing
    public var id: String { rawValue }
}

public enum FrameStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, box, rounded, double, dashed, brackets, pill, pointed, edged, train, monorail, hearts, flowers, alligator
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: "None"
        case .box: "Box"
        case .rounded: "Rounded"
        case .double: "Double"
        case .dashed: "Dashed"
        case .brackets: "Brackets"
        case .pill: "Pill"
        case .pointed: "Pointed"
        case .edged: "Edged"
        case .train: "Train"
        case .monorail: "Monorail"
        case .hearts: "Sweet Hearts"
        case .flowers: "Flowers"
        case .alligator: "Alligator"
        }
    }

    /// The pictures at each end of a picture frame, or nil for a frame drawn only with lines.
    /// `mirrorEnd` turns the end picture to face outward.
    public var endPictures: (start: FramePicture, end: FramePicture, mirrorEnd: Bool)? {
        switch self {
        case .train: (.steamEngine, .caboose, false)
        case .monorail: (.monorailCab, .monorailCab, true)   // a driver's cab at each end
        case .hearts: (.symbol("heart.fill"), .symbol("heart.fill"), false)
        case .flowers: (.symbol("camera.macro"), .symbol("camera.macro"), false)   // Apple's macro-mode icon is a tulip
        case .alligator: (.alligatorHead, .alligatorTail, false)
        default: nil
        }
    }

    /// What a picture frame runs along the bottom instead of lines along the top and bottom, if anything.
    public var track: FrameTrack? {
        switch self {
        case .train: .rail
        case .monorail: .beam
        default: nil
        }
    }
}

/// What a train-like frame runs on, along the bottom of the tape and under its pictures.
public enum FrameTrack: Sendable {
    /// A thin rail: the frame's bottom line.
    case rail
    /// A concrete beam a few rows thick.
    case beam

    /// The track's thickness, as a share of the tape's height.
    public var thickness: Double { self == .rail ? 0 : 0.12 }
}

/// A picture at one end of a picture frame.
public enum FramePicture: Hashable, Sendable {
    /// An SF Symbol, a little shorter than the tape so it sits between the frame's lines.
    case symbol(String)
    /// TapeLabel's own drawings, the full height of the tape. The frame's lines are the alligator's back and belly.
    case alligatorHead, alligatorTail
    /// TapeLabel's own drawings, the full height of the tape, on the frame's track.
    case steamEngine, caboose, monorailCab

    /// Whether the picture spans the full tape, joining the frame's lines.
    public var fillsTape: Bool { if case .symbol = self { false } else { true } }
}

public enum TapeColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case white, yellow, pink, mint, blue, clear, silver, gold
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .white: "White paper"
        case .yellow: "Yellow"
        case .pink: "Pink"
        case .mint: "Mint"
        case .blue: "Blue"
        case .clear: "Clear plastic"
        case .silver: "Metallic silver"
        case .gold: "Metallic gold"
        }
    }
    /// Approximate preview color (RGB 0...1).
    public var rgb: (Double, Double, Double) {
        switch self {
        case .white: (0.98, 0.98, 0.97)
        case .yellow: (0.99, 0.91, 0.35)
        case .pink: (0.98, 0.74, 0.82)
        case .mint: (0.68, 0.92, 0.80)
        case .blue: (0.62, 0.80, 0.96)
        case .clear: (0.90, 0.92, 0.94)
        case .silver: (0.80, 0.81, 0.83)
        case .gold: (0.86, 0.74, 0.45)
        }
    }
}

/// One element laid out left-to-right on the label. Flat on purpose so SwiftUI can bind fields directly.
public struct Segment: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var type: SegmentType

    // Text & date
    public var text = "Label"
    public var fontFamily = "Helvetica Neue"
    /// Font size in head rows; 0 = fit to the tape height.
    /// The app shows it in points: see `RenderSettings.points(fromDots:)`.
    public var fontSize: Double = 0
    public var bold = false
    public var italic = false
    public var underline = false
    public var strikethrough = false
    // Optional so labels saved before these styles still load. Use `isOutline`, `isShadow` and `isVertical`.
    public var outline: Bool?
    public var shadow: Bool?
    public var vertical: Bool?
    public var alignment: HAlign = .center
    public var letterSpacing: Double = 0

    // Symbol (SF Symbols name)
    public var symbolName = "star.fill"

    // QR / barcode
    public var payload = "https://example.com"
    /// Barcode bar width in feed columns.
    public var moduleWidth = 2

    // Image
    public var imageData: Data?
    public var dither = true
    public var threshold: Double = 0.5

    // Date
    public var dateFormat = "yyyy-MM-dd"
    public var dateOffsetDays = 0

    // Spacer
    public var widthMM: Double = 4

    /// White on black for this segment only.
    public var inverted = false

    public init(type: SegmentType) {
        self.type = type
        switch type {
        case .date: dateFormat = "MMM d, yyyy"
        default: break
        }
    }

    public static func text(_ s: String, bold: Bool = false) -> Segment {
        var seg = Segment(type: .text); seg.text = s; seg.bold = bold; return seg
    }

    public static func symbol(_ name: String) -> Segment {
        var seg = Segment(type: .symbol); seg.symbolName = name; return seg
    }

    /// Hollow letters: only their edges print.
    public var isOutline: Bool {
        get { outline ?? false }
        set { outline = newValue }
    }

    /// Letters with a solid shadow below and to the right, set apart by a thin gap.
    public var isShadow: Bool {
        get { shadow ?? false }
        set { shadow = newValue }
    }

    /// Each letter turned a quarter turn, so the text reads top to bottom when the label hangs with its start at the top.
    /// Lines sit side by side across the tape, the first at the bottom edge.
    public var isVertical: Bool {
        get { vertical ?? false }
        set { vertical = newValue }
    }

    public var summary: String {
        switch type {
        case .text: text.replacingOccurrences(of: "\n", with: " ⏎ ")
        case .symbol: symbolName
        case .date: dateFormat
        case .qrCode, .barcode: payload
        case .image: imageData == nil ? "No image" : "Image"
        case .spacer: String(format: "%.0f mm", widthMM)
        }
    }
}

public enum LengthMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto, fixed
    public var id: String { rawValue }
}

public struct LabelDesign: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    /// The name someone gave the label. Show `displayName`, which falls back to the label's text.
    public var name = LabelDesign.untitled
    /// True once someone has named the label (or it came from a Template); until then its name follows its text.
    /// Missing from labels saved before names followed the text: see `followsText`.
    public var hasCustomName: Bool?
    public var segments: [Segment] = [.text("Hello")]
    public var segmentSpacingMM: Double = 2
    public var frame: FrameStyle = .none
    public var lengthMode: LengthMode = .auto
    public var fixedLengthMM: Double = 50
    public var contentAlignment: HAlign = .center
    /// Blank tape before and after the printed content.
    public var marginMM: Double = 3
    public var invert = false
    public var mirror = false
    public var tape: TapeColor = .white
    public var modified = Date()

    public init() {}

    public init(name: String, segments: [Segment], frame: FrameStyle = .none) {
        self.name = name
        self.hasCustomName = true
        self.segments = segments
        self.frame = frame
    }

    /// A copy with a new identity, for "save as" or from a template.
    public func duplicated(name: String? = nil) -> LabelDesign {
        var d = self
        d.id = UUID()
        d.segments = segments.map { var s = $0; s.id = UUID(); return s }
        if let name { d.rename(name) }
        d.modified = Date()
        return d
    }

    public static let untitled = "Untitled Label"
    /// How much of the text a name takes.
    public static let nameLimit = 40

    /// Whether the name comes from the text. Labels saved before this was recorded follow it only if
    /// they were still "Untitled Label".
    public var followsText: Bool { !(hasCustomName ?? (name != Self.untitled)) }

    /// The name to show: the one someone gave it, or else the first line of its first text Element.
    public var displayName: String {
        guard followsText else { return name }
        for seg in segments where seg.type == .text {
            let line = seg.text.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty }
            guard let line else { continue }
            return line.count > Self.nameLimit ? line.prefix(Self.nameLimit) + "…" : line
        }
        return Self.untitled
    }

    /// Names the label, as typed. A blank name goes back to following the text.
    public mutating func rename(_ newName: String) {
        let blank = newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        name = blank ? Self.untitled : newName
        hasCustomName = !blank
    }
}

public extension LabelDesign {
    static let templates: [LabelDesign] = {
        var name = LabelDesign(name: "Name Tag", segments: [.text("Alex", bold: true)], frame: .rounded)
        name.lengthMode = .fixed; name.fixedLengthMM = 40

        var twoLine = LabelDesign(name: "Two Lines", segments: [.text("Line one\nLine two")])

        var pantry = LabelDesign(name: "Pantry", segments: [.text("Flour", bold: true), Segment(type: .date)], frame: .box)
        pantry.segments[1].fontSize = 12

        let cable = LabelDesign(name: "Cable", segments: [.symbol("bolt.fill"), .text("CHARGER", bold: true), .symbol("bolt.fill")])

        var wifi = LabelDesign(name: "Wi-Fi QR", segments: [Segment(type: .qrCode), .text("Scan for Wi-Fi")])
        wifi.segments[0].payload = "WIFI:T:WPA;S:Home;P:pass;;"

        var file = LabelDesign(name: "File Folder", segments: [.text("TAXES 2026", bold: true)], frame: .brackets)
        file.tape = .yellow

        var warn = LabelDesign(name: "Warning", segments: [.symbol("exclamationmark.triangle.fill"), .text("DO NOT UNPLUG", bold: true)])
        warn.invert = true

        let heart = LabelDesign(name: "Gift", segments: [.symbol("heart.fill"), .text("Happy Birthday"), .symbol("heart.fill")], frame: .pill)

        return [name, twoLine, pantry, cable, wifi, file, warn, heart]
    }()
}
