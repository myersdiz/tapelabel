// Writes TapeLabel's own Symbols (the Halloween and Christmas ones) as SF Symbols templates into the kit's asset catalog.
// Usage: swift scripts/make-symbols.swift   (run from the repo root)
//
// Each Symbol is drawn three times, at Ultralight, Regular and Black, with the same points, so macOS can
// interpolate every weight in between, Bold included. Heavier weights put more ink on the tape: cut-outs
// (eyes, teeth, bands) shrink, and Symbols without cut-outs (bat, spider) get chunkier.
//
// At tape size one dot is about 3.5 units here, so no detail is thinner than that.
import Foundation

struct Point {
    var x, y: Double
    static func + (a: Point, b: Point) -> Point { Point(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Point, b: Point) -> Point { Point(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Point, s: Double) -> Point { Point(x: a.x * s, y: a.y * s) }
}
func P(_ x: Double, _ y: Double) -> Point { Point(x: x, y: y) }
func fmt(_ v: Double) -> String { String(format: "%.3f", v) }

/// A closed outline: a start point and cubic Béziers (control, control, end) back round to it.
struct Shape {
    var start: Point
    var segments: [(Point, Point, Point)]

    var points: [Point] { [start] + segments.flatMap { [$0.0, $0.1, $0.2] } }

    func map(_ f: (Point) -> Point) -> Shape {
        Shape(start: f(start), segments: segments.map { (f($0.0), f($0.1), f($0.2)) })
    }

    /// Grown or shrunk about its own middle.
    func scaled(by s: Double) -> Shape {
        let pts = points, n = Double(pts.count)
        let c = P(pts.map(\.x).reduce(0, +) / n, pts.map(\.y).reduce(0, +) / n)
        return map { c + ($0 - c) * s }
    }

    /// Positive when it runs clockwise on screen (y grows downwards).
    var area: Double {
        let pts = points
        return zip(pts, pts.dropFirst() + [pts[0]]).map { $0.x * $1.y - $1.x * $0.y }.reduce(0, +)
    }

    var reversed: Shape {
        var ends = [start] + segments.map(\.2)
        ends.removeLast()
        let last = segments.last!.2
        let segs = zip(segments.reversed(), ends.reversed()).map { seg, end in (seg.1, seg.0, end) }
        return Shape(start: last, segments: segs)
    }

    /// Ink runs clockwise and cut-outs anticlockwise, so the non-zero fill rule leaves cut-outs blank.
    func oriented(clockwise: Bool) -> Shape { (area > 0) == clockwise ? self : reversed }

    var svg: String {
        func p(_ pt: Point) -> String { "\(fmt(pt.x)) \(fmt(pt.y))" }
        return "M" + p(start) + segments.map { "C" + p($0.0) + " " + p($0.1) + " " + p($0.2) }.joined() + "Z"
    }

    static func curves(_ start: Point, _ segments: [(Point, Point, Point)]) -> Shape { Shape(start: start, segments: segments) }

    static func polygon(_ pts: [Point]) -> Shape {
        Shape(start: pts[0], segments: zip(pts, pts.dropFirst() + [pts[0]]).map { a, b in (a + (b - a) * (1.0 / 3), a + (b - a) * (2.0 / 3), b) })
    }

    static func ellipse(_ c: Point, _ rx: Double, _ ry: Double) -> Shape {
        let k = 0.5523
        return curves(P(c.x, c.y - ry), [
            (P(c.x + rx * k, c.y - ry), P(c.x + rx, c.y - ry * k), P(c.x + rx, c.y)),
            (P(c.x + rx, c.y + ry * k), P(c.x + rx * k, c.y + ry), P(c.x, c.y + ry)),
            (P(c.x - rx * k, c.y + ry), P(c.x - rx, c.y + ry * k), P(c.x - rx, c.y)),
            (P(c.x - rx, c.y - ry * k), P(c.x - rx * k, c.y - ry), P(c.x, c.y - ry)),
        ])
    }

    /// A line through `pts`, `width` thick, as an outline.
    static func stroke(_ pts: [Point], width: Double) -> Shape {
        func normal(_ a: Point, _ b: Point) -> Point {
            let d = b - a, len = (d.x * d.x + d.y * d.y).squareRoot()
            return P(-d.y / len, d.x / len)
        }
        let h = width / 2
        var left: [Point] = [], right: [Point] = []
        for i in pts.indices {
            var n: Point
            if i == 0 { n = normal(pts[0], pts[1]) }
            else if i == pts.count - 1 { n = normal(pts[i - 1], pts[i]) }
            else {
                // Mitre: the average normal, lengthened so the line keeps its width round the bend.
                let n1 = normal(pts[i - 1], pts[i]), n2 = normal(pts[i], pts[i + 1])
                let avg = (n1 + n2) * 0.5, dot = avg.x * n1.x + avg.y * n1.y
                n = avg * (1 / max(dot, 0.4))
            }
            left.append(pts[i] + n * h)
            right.append(pts[i] - n * h)
        }
        return polygon(left + right.reversed())
    }
}

/// Mirror image across the vertical line x = `axis`.
func mirrored(_ s: Shape, axis: Double) -> Shape { s.map { P(2 * axis - $0.x, $0.y) } }

/// One drawn weight: 0 is Ultralight, 1 Regular, 2 Black.
struct Weight {
    var name: String
    var index: Int
    var x: Double   // where it sits in the template
    /// How much cut-outs grow or shrink.
    var cutOut: Double { [1.12, 1.0, 0.82][index] }
    /// How much Symbols without cut-outs thicken.
    var chunk: Double { [0.88, 1.0, 1.18][index] }
}
let weights = [Weight(name: "Ultralight", index: 0, x: 500), Weight(name: "Regular", index: 1, x: 1500), Weight(name: "Black", index: 2, x: 2500)]

struct Symbol {
    var name: String
    var width: Double
    var draw: (Weight) -> (ink: [Shape], cutOuts: [Shape])
}

/// For Symbols whose weights differ only in cut-out size.
func cutOutSymbol(_ name: String, width: Double, ink: [Shape], cutOuts: [Shape]) -> Symbol {
    Symbol(name: name, width: width) { w in (ink, cutOuts.map { $0.scaled(by: w.cutOut) }) }
}

// Coordinates: x from the left margin, y up from the baseline is negative. Capitals are about 70.5 tall.

/// A friendly sheet ghost: a round head, a wavy hem, two oval eyes and a small "o" mouth.
let ghost: Symbol = {
    let k = 0.5523, r = 33.0, cx = 33.0, cy = -47.0
    let body = Shape.curves(P(0, cy), [
        (P(0, cy - r * k), P(cx - r * k, cy - r), P(cx, cy - r)),            // head
        (P(cx + r * k, cy - r), P(66, cy - r * k), P(66, cy)),
        (P(66, -20), P(66, -6), P(66, 4)),                                   // right side
        (P(60, -8), P(50, -8), P(44, 4)),                                    // wavy hem, right to left
        (P(38, -8), P(28, -8), P(22, 4)),
        (P(16, -8), P(6, -8), P(0, 4)),
        (P(0, -6), P(0, -20), P(0, cy)),                                     // left side
    ])
    return cutOutSymbol("tapelabel.ghost", width: 66, ink: [body], cutOuts: [
        .ellipse(P(21, -51), 6, 9), .ellipse(P(45, -51), 6, 9),              // eyes
        .ellipse(P(33, -31), 4.5, 6),                                        // mouth
    ])
}()

/// A carved pumpkin: three lobes, a short stem, triangle eyes and nose, and a jagged grin.
let jackOLantern = cutOutSymbol("tapelabel.jackolantern", width: 72, ink: [
    .curves(P(24, -63), [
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

/// A friendly skull, no crossbones: a round cranium and a jaw, with eye sockets, nose and gaps between the teeth cut out.
let skull = cutOutSymbol("tapelabel.skull", width: 64, ink: [
    .ellipse(P(32, -46), 32, 30),                                            // cranium
    .polygon([P(14, -24), P(50, -24), P(50, -8), P(46, -1), P(18, -1), P(14, -8)]),   // jaw
], cutOuts: [
    .ellipse(P(20, -44), 9, 10), .ellipse(P(44, -44), 9, 10),                // eye sockets
    .polygon([P(32, -35), P(27.5, -26), P(36.5, -26)]),                      // nose
] + [24.0, 32, 40].map { x in .polygon([P(x - 1.8, -16), P(x - 1.8, -5), P(x + 1.8, -5), P(x + 1.8, -16)]) })   // teeth

/// A bat flying towards you: wings spread with scalloped lower edges, pointed ears, no face.
/// Heavier weights lower the wings' bottom edge, so the wings get chunkier. The ears, wingtips and the body's point
/// stay put: a taller bat would only be scaled down to fit the tape.
let bat = Symbol(name: "tapelabel.bat", width: 96) { w in
    func scallop(_ a: Point, _ b: Point) -> (Point, Point, Point) {
        // A curve bowing up between two wing points.
        (a + (b - a) * 0.3 + P(0, -7), a + (b - a) * 0.7 + P(0, -7), b)
    }
    func line(_ a: Point, _ b: Point) -> (Point, Point, Point) { (a + (b - a) * (1.0 / 3), a + (b - a) * (2.0 / 3), b) }
    let top = [P(0, -50), P(16, -57), P(30, -56), P(41, -50), P(42, -63), P(46.5, -55), P(49.5, -55), P(54, -63), P(55, -50),
               P(66, -56), P(80, -57), P(96, -50)]
    let drop = (w.chunk - 1) * 30
    let bottom = [P(96, -50), P(88, -30 + drop), P(74, -27 + drop), P(60, -21 + drop), P(48, -15),
                  P(36, -21 + drop), P(22, -27 + drop), P(8, -30 + drop), P(0, -50)]
    var segs = zip(top, top.dropFirst()).map(line)
    segs += zip(bottom, bottom.dropFirst()).enumerated().map { i, pair in
        i == 3 || i == 4 ? line(pair.0, pair.1) : scallop(pair.0, pair.1)   // the body's bottom stays pointed
    }
    return ([Shape.curves(top[0], segs)], [])
}

/// A spider hanging from its thread: a small head, a round body and eight bent legs. Heavier weights thicken the legs.
let spider = Symbol(name: "tapelabel.spider", width: 64) { w in
    let leg = 4.5 * w.chunk
    let left: [[Point]] = [
        [P(26, -48), P(12, -60), P(3, -50)],
        [P(25, -42), P(8, -49), P(1, -36)],
        [P(25, -36), P(8, -31), P(3, -18)],
        [P(26, -30), P(14, -19), P(10, -5)],
    ]
    let legs = left.flatMap { pts in [Shape.stroke(pts, width: leg), mirrored(.stroke(pts, width: leg), axis: 32)] }
    return ([.ellipse(P(32, -38), 11, 13), .ellipse(P(32, -55), 6.5, 6), .stroke([P(32, -84), P(32, -58)], width: 3.5 * w.chunk)] + legs, [])
}

/// A pointed witch's hat with a bent tip, a wide brim and a band cut out.
let witchHat = cutOutSymbol("tapelabel.witchhat", width: 72, ink: [
    .ellipse(P(36, -10), 36, 8),                                             // brim
    .curves(P(16, -14), [                                                    // cone, bending right at the tip
        (P(20, -30), P(26, -52), P(36, -66)),
        (P(41, -73), P(47, -78), P(54, -80)),
        (P(48, -72), P(44, -62), P(45, -48)),
        (P(46, -34), P(52, -22), P(56, -14)),
        (P(43, -12), P(29, -12), P(16, -14)),
    ]),
], cutOuts: [
    .polygon([P(23.5, -30), P(20.5, -21), P(51.5, -21), P(48.5, -30)]),       // band
])

/// A rounded headstone with a cross cut out.
let tombstone = cutOutSymbol("tapelabel.tombstone", width: 52, ink: [
    {
        let k = 0.5523, r = 26.0, cx = 26.0, cy = -50.0
        return Shape.curves(P(0, 0), [
            (P(0, -17), P(0, -33), P(0, cy)),
            (P(0, cy - r * k), P(cx - r * k, cy - r), P(cx, cy - r)),
            (P(cx + r * k, cy - r), P(52, cy - r * k), P(52, cy)),
            (P(52, -33), P(52, -17), P(52, 0)),
            (P(35, 0), P(17, 0), P(0, 0)),
        ])
    }(),
], cutOuts: [
    .polygon([P(22, -62), P(22, -51), P(13, -51), P(13, -43), P(22, -43), P(22, -20),
              P(30, -20), P(30, -43), P(39, -43), P(39, -51), P(30, -51), P(30, -62)]),
])

/// A round sweet in a wrapper twisted at both ends, with stripes across it cut out.
let candy: Symbol = {
    let c = P(46, -36)
    let wing = Shape.polygon([P(4, -54), P(34, -40), P(34, -32), P(4, -18), P(9, -27), P(2, -36), P(9, -45)])
    let d = P(0.7071, -0.7071), n = P(0.7071, 0.7071)   // along and across the stripes
    let stripes = [-6.5, 6.5].map { o -> Shape in
        let len = (14.5 * 14.5 - o * o).squareRoot()
        let a = c + n * (o - 2.25), b = c + n * (o + 2.25)
        return .polygon([a - d * len, a + d * len, b + d * len, b - d * len])
    }
    return cutOutSymbol("tapelabel.candy", width: 92, ink: [.ellipse(c, 18, 18), wing, mirrored(wing, axis: 46)], cutOuts: stripes)
}()

/// A five-pointed star, point up.
func star(_ c: Point, outer: Double, inner: Double) -> Shape {
    .polygon((0..<10).map { i in
        let r = i % 2 == 0 ? outer : inner, a = Double(i) * .pi / 5
        return P(c.x + r * sin(a), c.y - r * cos(a))
    })
}

/// A fir tree in three tiers, a star on top and a short trunk, with round baubles cut out of the branches.
let tree = cutOutSymbol("tapelabel.tree", width: 64, ink: [
    .polygon([P(32, -69), P(46, -50), P(39, -50), P(54, -32), P(45, -32), P(64, -12), P(0, -12), P(19, -32), P(10, -32),
              P(25, -50), P(18, -50)]),                                       // branches
    .polygon([P(26, -13), P(38, -13), P(38, 0), P(26, 0)]),                   // trunk
    star(P(32, -76), outer: 10, inner: 4.5),
], cutOuts: [
    .ellipse(P(33, -56), 4.5, 4.5), .ellipse(P(26, -39), 4.5, 4.5),          // baubles
    .ellipse(P(42, -23), 4.5, 4.5), .ellipse(P(20, -21), 4.5, 4.5),
])

/// Santa's face: a hat flopping to the right with a pompom, a fur band, eyes and a nose, a moustache and a big beard.
/// The face shows as blank tape inside the band and beard; heavier weights shrink it.
let santa = Symbol(name: "tapelabel.santa", width: 68) { w in
    let hat = Shape.curves(P(10, -60), [
        (P(14, -72), P(24, -83), P(38, -84)),
        (P(50, -85), P(58, -79), P(61, -70)),                                 // tip, flopping right
        (P(57, -69), P(53, -72), P(48, -74)),
        (P(51, -69), P(53, -64), P(54, -60)),
        (P(39, -60), P(25, -60), P(10, -60)),
    ])
    let band = Shape.polygon([P(5, -56), P(59, -56), P(62, -52), P(62, -48), P(59, -44), P(5, -44), P(2, -48), P(2, -52)])
    let beard = Shape.curves(P(4, -46), [
        (P(4, -24), P(16, -4), P(32, 0)),
        (P(48, -4), P(60, -24), P(60, -46)),
        (P(41, -46), P(23, -46), P(4, -46)),
    ])
    let face = Shape.ellipse(P(32, -34), 19, 11.5).scaled(by: w.cutOut)
    let features = [Shape.ellipse(P(24, -37), 3, 3.5), .ellipse(P(40, -37), 3, 3.5),   // eyes
                    .ellipse(P(32, -30), 4.5, 3.5),                                     // nose
                    .ellipse(P(24, -24), 9, 4.5), .ellipse(P(40, -24), 9, 4.5)]         // moustache
    // The features wind like ink, so the non-zero fill rule prints them inside the blank face.
    return ([hat, .ellipse(P(62, -68), 6, 6), band, beard] + features, [face])
}

/// A wrapped present: a lid and a box with a ribbon cut out down the middle, and a bow on top.
let present: Symbol = {
    let loop = Shape.curves(P(32, -56), [(P(22, -56), P(9, -60), P(11, -69)), (P(13, -78), P(26, -72), P(32, -56))])
    let hole = Shape.ellipse(P(20, -65), 4, 3)
    return cutOutSymbol("tapelabel.present", width: 64, ink: [
        .polygon([P(0, -54), P(64, -54), P(64, -42), P(0, -42)]),             // lid
        .polygon([P(4, -38), P(60, -38), P(60, 0), P(4, 0)]),                  // box
        loop, mirrored(loop, axis: 32), .ellipse(P(32, -57), 5, 4),           // bow
    ], cutOuts: [
        .polygon([P(28.5, -52), P(35.5, -52), P(35.5, -2), P(28.5, -2)]),     // ribbon
        hole, mirrored(hole, axis: 32),
    ])
}()

/// A snowman: a round body and head, a top hat, stick arms, coal eyes and buttons cut out, and a carrot nose.
let snowman = Symbol(name: "tapelabel.snowman", width: 68) { w in
    let arm = Shape.stroke([P(17, -30), P(8, -36), P(2, -44)], width: 4 * w.chunk)
    let ink: [Shape] = [
        .ellipse(P(34, -20), 20, 20), .ellipse(P(34, -54), 12, 12),          // body, head
        .polygon([P(20, -70), P(48, -70), P(48, -65), P(20, -65)]),           // hat brim
        .polygon([P(25, -84), P(43, -84), P(43, -69), P(25, -69)]),           // hat
        arm, mirrored(arm, axis: 34),
    ]
    let cutOuts: [Shape] = [
        .ellipse(P(29, -57), 2.8, 2.8), .ellipse(P(39, -57), 2.8, 2.8),      // eyes
        .polygon([P(33, -52), P(33, -48), P(42, -50)]),                       // carrot nose
        .ellipse(P(34, -28), 3.5, 3.5), .ellipse(P(34, -16), 3.5, 3.5),      // buttons
    ]
    return (ink, cutOuts.map { $0.scaled(by: w.cutOut) })
}

/// A Christmas stocking with its toe to the right, a deep cuff and two stripes cut out of the leg.
let stocking = cutOutSymbol("tapelabel.stocking", width: 54, ink: [
    .polygon([P(6, -80), P(42, -80), P(42, -66), P(6, -66)]),                 // cuff
    .curves(P(10, -62), [
        (P(19, -62), P(29, -62), P(38, -62)),
        (P(38, -51), P(38, -41), P(38, -30)),
        (P(38, -26), P(42, -24), P(46, -23)),
        (P(55, -21), P(57, -5), P(46, -2)),                                   // toe
        (P(38, 0), P(26, 1), P(18, -1)),
        (P(8, -4), P(10, -12), P(10, -20)),                                   // heel
        (P(10, -34), P(10, -48), P(10, -62)),
    ]),
], cutOuts: [
    .polygon([P(15, -53), P(33, -53), P(33, -49), P(15, -49)]),
    .polygon([P(15, -43), P(33, -43), P(33, -39), P(15, -39)]),
])

/// A candy cane, hook to the left, with slanting stripes cut out of the stick. Heavier weights narrow the stripes.
let candyCane = Symbol(name: "tapelabel.candycane", width: 40) { w in
    let c = P(20, -60), r = 14.0
    let hook = [P(6, -52)] + stride(from: 180.0, through: 0, by: -15).map { a in P(c.x + r * cos(a * .pi / 180), c.y - r * sin(a * .pi / 180)) }
    let cane = Shape.stroke(hook + [P(34, -2)], width: 12)
    let t = 4.5 * w.cutOut
    let stripes = [-44.0, -28, -12].map { y -> Shape in
        .polygon([P(28.4, y + 4 - t / 2), P(39.6, y - 4 - t / 2), P(39.6, y - 4 + t / 2), P(28.4, y + 4 + t / 2)])
    }
    return ([cane], stripes)
}

/// A round Christmas bauble with a cap and a hanging loop, and two bands cut out across it.
let bauble = cutOutSymbol("tapelabel.bauble", width: 52, ink: [
    .ellipse(P(26, -26), 26, 26),                                             // ball
    .polygon([P(18, -61), P(34, -61), P(34, -50), P(18, -50)]),               // cap
    .ellipse(P(26, -67), 6, 6),                                               // loop
], cutOuts: [
    .ellipse(P(26, -67), 2.8, 2.8),
    .polygon([P(6, -35.5), P(46, -35.5), P(46, -30.5), P(6, -30.5)]),
    .polygon([P(6, -21.5), P(46, -21.5), P(46, -16.5), P(6, -16.5)]),
])

/// A gingerbread man: round head, arms out, legs apart, with eyes, a smile and buttons cut out.
let gingerbread: Symbol = {
    let leg = Shape.stroke([P(27, -17), P(17, -5)], width: 13)
    return cutOutSymbol("tapelabel.gingerbread", width: 64, ink: [
        .ellipse(P(32, -64), 13, 13),                                         // head
        .ellipse(P(32, -34), 14, 18),                                         // body
        .stroke([P(6, -44), P(20, -50), P(44, -50), P(58, -44)], width: 12), // arms
        .ellipse(P(6, -44), 6, 6), .ellipse(P(58, -44), 6, 6),                // hands
        leg, mirrored(leg, axis: 32),
        .ellipse(P(16.5, -4), 6.5, 6.5), .ellipse(P(47.5, -4), 6.5, 6.5),    // feet
    ], cutOuts: [
        .ellipse(P(27, -67), 3, 3), .ellipse(P(37, -67), 3, 3),              // eyes
        .stroke([P(26, -60), P(32, -57), P(38, -60)], width: 3.5),           // smile
        .ellipse(P(32, -37), 3.5, 3.5), .ellipse(P(32, -27), 3.5, 3.5),      // buttons
    ])
}()

let symbols = [ghost, jackOLantern, skull, bat, spider, witchHat, tombstone, candy,
               tree, santa, present, snowman, stocking, candyCane, bauble, gingerbread]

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
        let (ink, cutOuts) = symbol.draw(w)
        let d = (ink.map { $0.oriented(clockwise: true) } + cutOuts.map { $0.oriented(clockwise: false) }).map(\.svg).joined()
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
for symbol in symbols {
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
