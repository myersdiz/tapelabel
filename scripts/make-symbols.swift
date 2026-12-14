// Writes TapeLabel's own symbols (the Halloween ones) as SF Symbols templates into the kit's asset catalog.
// Usage: swift scripts/make-symbols.swift   (run from the repo root)
//
// Each symbol is drawn three times, at Ultralight, Regular and Black, with the same points, so macOS can
// interpolate every weight in between, Bold included. The body stays the same; heavier weights shrink the
// cut-outs (eyes, mouth), so more ink lands on the tape.
import Foundation

struct Point { var x, y: Double }

/// A closed outline. Ink outlines go clockwise and cut-outs go anticlockwise (as seen on screen), so the
/// non-zero fill rule leaves the cut-outs blank.
enum Shape {
    case polygon([Point])
    case curves(start: Point, segments: [(Point, Point, Point)])   // cubic Béziers: control, control, end
    case ellipse(center: Point, rx: Double, ry: Double, cutOut: Bool)

    func scaled(by s: Double) -> Shape {
        guard s != 1 else { return self }
        switch self {
        case .polygon(let points):
            let c = Point(x: points.map(\.x).reduce(0, +) / Double(points.count), y: points.map(\.y).reduce(0, +) / Double(points.count))
            return .polygon(points.map { Point(x: c.x + ($0.x - c.x) * s, y: c.y + ($0.y - c.y) * s) })
        case .ellipse(let center, let rx, let ry, let cutOut):
            return .ellipse(center: center, rx: rx * s, ry: ry * s, cutOut: cutOut)
        case .curves:
            return self
        }
    }

    var svg: String {
        func p(_ pt: Point) -> String { "\(fmt(pt.x)) \(fmt(pt.y))" }
        switch self {
        case .polygon(let points):
            return "M" + p(points[0]) + points.dropFirst().map { "L" + p($0) }.joined() + "Z"
        case .curves(let start, let segments):
            return "M" + p(start) + segments.map { "C" + p($0.0) + " " + p($0.1) + " " + p($0.2) }.joined() + "Z"
        case .ellipse(let c, let rx, let ry, let cutOut):
            let k = 0.5523
            let top = Point(x: c.x, y: c.y - ry), right = Point(x: c.x + rx, y: c.y)
            let bottom = Point(x: c.x, y: c.y + ry), left = Point(x: c.x - rx, y: c.y)
            let start = top
            let quarters: [(Point, Point, Point)] = cutOut
                ? [(Point(x: c.x - rx * k, y: top.y), Point(x: left.x, y: c.y - ry * k), left),
                   (Point(x: left.x, y: c.y + ry * k), Point(x: c.x - rx * k, y: bottom.y), bottom),
                   (Point(x: c.x + rx * k, y: bottom.y), Point(x: right.x, y: c.y + ry * k), right),
                   (Point(x: right.x, y: c.y - ry * k), Point(x: c.x + rx * k, y: top.y), top)]
                : [(Point(x: c.x + rx * k, y: top.y), Point(x: right.x, y: c.y - ry * k), right),
                   (Point(x: right.x, y: c.y + ry * k), Point(x: c.x + rx * k, y: bottom.y), bottom),
                   (Point(x: c.x - rx * k, y: bottom.y), Point(x: left.x, y: c.y + ry * k), left),
                   (Point(x: left.x, y: c.y - ry * k), Point(x: c.x - rx * k, y: top.y), top)]
            return Shape.curves(start: start, segments: quarters).svg
        }
    }
}

func fmt(_ v: Double) -> String { String(format: "%.3f", v) }
func P(_ x: Double, _ y: Double) -> Point { Point(x: x, y: y) }

struct Symbol {
    var name: String
    var width: Double
    var ink: [Shape]
    var cutOuts: [Shape]
}

// Coordinates: x from the left margin, y up from the baseline is negative. Capitals are about 70.5 tall.

/// A friendly sheet ghost: a round head, a wavy hem, two oval eyes and a small "o" mouth.
let ghost: Symbol = {
    let k = 0.5523, r = 33.0, cx = 33.0, cy = -47.0
    let body = Shape.curves(start: P(0, cy), segments: [
        (P(0, cy - r * k), P(cx - r * k, cy - r), P(cx, cy - r)),            // head
        (P(cx + r * k, cy - r), P(66, cy - r * k), P(66, cy)),
        (P(66, -20), P(66, -6), P(66, 4)),                                   // right side
        (P(60, -8), P(50, -8), P(44, 4)),                                    // wavy hem, right to left
        (P(38, -8), P(28, -8), P(22, 4)),
        (P(16, -8), P(6, -8), P(0, 4)),
        (P(0, -6), P(0, -20), P(0, cy)),                                     // left side
    ])
    return Symbol(name: "tapelabel.ghost", width: 66, ink: [body], cutOuts: [
        .ellipse(center: P(21, -51), rx: 6, ry: 9, cutOut: true),
        .ellipse(center: P(45, -51), rx: 6, ry: 9, cutOut: true),
        .ellipse(center: P(33, -31), rx: 4.5, ry: 6, cutOut: true),
    ])
}()

/// A carved pumpkin: three lobes, a short stem, triangle eyes and nose, and a jagged grin.
let jackOLantern = Symbol(name: "tapelabel.jackolantern", width: 72, ink: [
    .curves(start: P(24, -63), segments: [
        (P(28, -67), P(32, -68), P(36, -68)),                                // middle lobe, top
        (P(40, -68), P(44, -67), P(48, -63)),
        (P(60, -70), P(72, -58), P(72, -34)),                                // right lobe
        (P(72, -10), P(60, 2), P(48, -4)),
        (P(44, -1), P(40, 0), P(36, 0)),                                     // middle lobe, bottom
        (P(32, 0), P(28, -1), P(24, -4)),
        (P(12, 2), P(0, -10), P(0, -34)),                                    // left lobe
        (P(0, -58), P(12, -70), P(24, -63)),
    ]),
    .polygon([P(32, -65), P(33, -77), P(40, -80), P(42, -76), P(38.5, -74), P(39, -65)]),   // stem
], cutOuts: [
    .polygon([P(22, -58), P(14, -45), P(30, -45)]),                          // eyes
    .polygon([P(50, -58), P(42, -45), P(58, -45)]),
    .polygon([P(36, -44), P(31, -35), P(41, -35)]),                          // nose
    .polygon([P(12, -31), P(22, -17), P(32, -13), P(32, -19), P(38, -19), P(38, -12.5), P(50, -16), P(60, -31),
              P(46, -26), P(46, -21), P(40, -21), P(40, -25), P(28, -25.5), P(28, -21), P(22, -21), P(22, -27)]),   // grin
])

/// How much the cut-outs grow or shrink at each drawn weight, and where each weight sits in the template.
let weights: [(name: String, cutOutScale: Double, x: Double)] = [("Ultralight", 1.12, 500), ("Regular", 1.0, 1500), ("Black", 0.82, 2500)]

func template(_ symbol: Symbol) -> String {
    let baselineS = 696.0, capS = 625.541
    var guides = """
        <line id="Baseline-S" x1="263" x2="3036" y1="\(baselineS)" y2="\(baselineS)" stroke="#27AAE1" stroke-width="0.5"/>
        <line id="Capline-S" x1="263" x2="3036" y1="\(capS)" y2="\(capS)" stroke="#27AAE1" stroke-width="0.5"/>
        <line id="Baseline-M" x1="263" x2="3036" y1="1126" y2="1126" stroke="#27AAE1" stroke-width="0.5"/>
        <line id="Capline-M" x1="263" x2="3036" y1="1055.54" y2="1055.54" stroke="#27AAE1" stroke-width="0.5"/>
        <line id="Baseline-L" x1="263" x2="3036" y1="1556" y2="1556" stroke="#27AAE1" stroke-width="0.5"/>
        <line id="Capline-L" x1="263" x2="3036" y1="1485.54" y2="1485.54" stroke="#27AAE1" stroke-width="0.5"/>

    """
    var glyphs = ""
    for w in weights {
        let left = w.x - 4, right = w.x + symbol.width + 4
        guides += """
            <line id="left-margin-\(w.name)-S" x1="\(fmt(left))" x2="\(fmt(left))" y1="600.785" y2="720.121" stroke="#00AEEF" stroke-width="0.5"/>
            <line id="right-margin-\(w.name)-S" x1="\(fmt(right))" x2="\(fmt(right))" y1="600.785" y2="720.121" stroke="#00AEEF" stroke-width="0.5"/>

        """
        let d = (symbol.ink + symbol.cutOuts.map { $0.scaled(by: w.cutOutScale) }).map(\.svg).joined()
        glyphs += """
            <g id="\(w.name)-S" transform="matrix(1 0 0 1 \(fmt(w.x)) \(baselineS))">
              <path d="\(d)"/>
            </g>

        """
    }
    return """
    <?xml version="1.0" encoding="UTF-8"?>
    <!-- Generated by scripts/make-symbols.swift. Edit the script, not this file. -->
    <svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
     <g id="Notes">
      <text id="template-version" x="2973" y="1933" font-size="13">Template v.3.0</text>
      <text id="descriptive-name" x="263" y="1933" font-size="13">\(symbol.name)</text>
     </g>
     <g id="Guides">
    \(guides) </g>
     <g id="Symbols">
    \(glyphs) </g>
    </svg>

    """
}

let catalog = URL(fileURLWithPath: "Sources/LetraTagKit/Resources/Symbols.xcassets")
let fm = FileManager.default
try fm.createDirectory(at: catalog, withIntermediateDirectories: true)
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#.appending("\n").write(to: catalog.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
for symbol in [ghost, jackOLantern] {
    let set = catalog.appendingPathComponent("\(symbol.name).symbolset")
    try fm.createDirectory(at: set, withIntermediateDirectories: true)
    try template(symbol).write(to: set.appendingPathComponent("\(symbol.name).svg"), atomically: true, encoding: .utf8)
    let contents = """
    {
      "info" : { "author" : "xcode", "version" : 1 },
      "symbols" : [ { "filename" : "\(symbol.name).svg", "idiom" : "universal" } ]
    }

    """
    try contents.write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    print("Wrote \(set.path)")
}
