import SwiftUI

/// The TapeLabel cartridge mark, drawn from the same geometry as `Resources/Logo/mark.svg`.
/// The cartridge body follows the text colour: dark in light mode, light in dark mode.
struct TapeLabelMark: View {
    @Environment(\.colorScheme) private var scheme

    /// The mark's drawing box, in the SVG's units.
    static let box = CGRect(x: 4, y: 6, width: 124, height: 88)
    /// Where the tape's bottom edge sits, as a fraction of the height: the wordmark's baseline lines up with it.
    static let tapeBaseline = (82 - box.minY) / box.height

    private static let ink = Color(red: 0x1B / 255, green: 0x1D / 255, blue: 0x21 / 255)
    private static let yellow = Color(red: 0xF2 / 255, green: 0xC2 / 255, blue: 0x30 / 255)
    private static let darkYellow = Color(red: 0xB8 / 255, green: 0x8A / 255, blue: 0x0E / 255)

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / Self.box.width, size.height / Self.box.height)
            ctx.translateBy(x: (size.width - Self.box.width * s) / 2, y: (size.height - Self.box.height * s) / 2)
            ctx.scaleBy(x: s, y: s)
            ctx.translateBy(x: -Self.box.minX, y: -Self.box.minY)

            let body = scheme == .dark ? Color(white: 0.95) : Self.ink

            // Tape coming out of the cartridge, with a fishtail end.
            var tape = Path()
            tape.addLines([CGPoint(x: 80, y: 64), CGPoint(x: 124, y: 64), CGPoint(x: 116, y: 73),
                           CGPoint(x: 124, y: 82), CGPoint(x: 80, y: 82)])
            tape.closeSubpath()
            ctx.fill(tape, with: .color(.white))
            ctx.stroke(tape, with: .color(body), style: StrokeStyle(lineWidth: 4, lineJoin: .round))

            // Cartridge: square body with one large rounded corner.
            var cartridge = Path()
            cartridge.move(to: CGPoint(x: 20, y: 10))
            cartridge.addLine(to: CGPoint(x: 48, y: 10))
            cartridge.addArc(tangent1End: CGPoint(x: 84, y: 10), tangent2End: CGPoint(x: 84, y: 46), radius: 36)
            cartridge.addArc(tangent1End: CGPoint(x: 84, y: 90), tangent2End: CGPoint(x: 80, y: 90), radius: 4)
            cartridge.addArc(tangent1End: CGPoint(x: 8, y: 90), tangent2End: CGPoint(x: 8, y: 78), radius: 12)
            cartridge.addArc(tangent1End: CGPoint(x: 8, y: 10), tangent2End: CGPoint(x: 20, y: 10), radius: 12)
            cartridge.closeSubpath()
            ctx.fill(cartridge, with: .color(body))

            // A "T" printed on the tape.
            var letter = Path()
            letter.move(to: CGPoint(x: 94, y: 68.5)); letter.addLine(to: CGPoint(x: 106, y: 68.5))
            letter.move(to: CGPoint(x: 100, y: 68.5)); letter.addLine(to: CGPoint(x: 100, y: 77.5))
            ctx.stroke(letter, with: .color(Self.ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))

            // The roll, seen through the round label.
            func circle(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: 46 - r, y: 46 - r, width: r * 2, height: r * 2))
            }
            ctx.fill(circle(23), with: .color(Self.yellow))
            ctx.stroke(circle(14), with: .color(Self.darkYellow), lineWidth: 2)
            ctx.fill(circle(6), with: .color(Self.ink))
        }
        .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The mark with the "TapeLabel" wordmark, shown at the top of the sidebar.
struct TapeLabelLogo: View {
    var height: CGFloat = 32

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: height * 0.16) {
            TapeLabelMark()
                .frame(height: height)
                .alignmentGuide(.lastTextBaseline) { $0.height * TapeLabelMark.tapeBaseline }
            // Space Grotesk ships in the app bundle; elsewhere (swift run) the system font stands in.
            (Text("Tape").fontWeight(.bold) + Text("Label").fontWeight(.medium))
                .font(.custom("Space Grotesk", size: height * 0.53))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("TapeLabel")
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    TapeLabelLogo().padding()
}
