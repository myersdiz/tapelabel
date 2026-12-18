import CoreGraphics
import Foundation

// The few places where drawing differs between macOS (AppKit) and iOS (UIKit). The renderer itself is shared,
// so a label prints the same from either app.

#if canImport(AppKit)
import AppKit

public typealias PlatformImage = NSImage
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor

enum Platform {
    static let deviceName = "Mac"

    /// Makes `ctx`, whose y axis points up, the target for text drawing. Balance with `endDrawing`.
    static func beginDrawing(in ctx: CGContext) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    }

    static func endDrawing() { NSGraphicsContext.restoreGraphicsState() }

    /// Draws text in a rect of the current context, whose y axis points up.
    static func draw(_ text: NSAttributedString, in rect: CGRect) {
        text.draw(with: rect, options: [.usesLineFragmentOrigin])
    }

    static func font(family: String, bold: Bool, italic: Bool, size: Double) -> NSFont {
        var traits: NSFontTraitMask = []
        if bold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }
        let fm = NSFontManager.shared
        var f = fm.font(withFamily: family, traits: traits, weight: 5, size: size)
            ?? NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        if bold && !fm.traits(of: f).contains(.boldFontMask) { f = fm.convert(f, toHaveTrait: .boldFontMask) }
        if italic && !fm.traits(of: f).contains(.italicFontMask) { f = fm.convert(f, toHaveTrait: .italicFontMask) }
        return f
    }

    static func cgImage(from data: Data) -> CGImage? {
        NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    /// A symbol's shape, `pointSize` large, on a transparent background. Its colour is undefined.
    static func rasterize(symbol: NSImage, pointSize: Double, bold: Bool) -> CGImage? {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: bold ? .bold : .regular)
            .applying(.preferringMonochrome())
        guard let img = symbol.withSymbolConfiguration(config) else { return nil }
        let size = img.size
        let w = Int(size.width.rounded(.up)), h = Int(size.height.rounded(.up))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                                space: CGColorSpaceCreateDeviceRGB(),
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        beginDrawing(in: ctx)
        img.draw(in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        endDrawing()
        return ctx.makeImage()
    }

    static func systemSymbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)
    }

    static func symbol(_ name: String, in bundle: Bundle) -> NSImage? {
        NSImage(symbolName: name, bundle: bundle, variableValue: 1)
    }
}
#else
import UIKit

public typealias PlatformImage = UIImage
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor

enum Platform {
    static let deviceName = "iPhone"

    /// Makes `ctx`, whose y axis points up, the target for text drawing. Balance with `endDrawing`.
    static func beginDrawing(in ctx: CGContext) { UIGraphicsPushContext(ctx) }

    static func endDrawing() { UIGraphicsPopContext() }

    /// Draws text in a rect of the current context, whose y axis points up.
    /// UIKit draws text for a y axis that points down, so the rect is turned over around its middle.
    static func draw(_ text: NSAttributedString, in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.translateBy(x: 0, y: rect.minY + rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        thickened(text).draw(with: rect, options: [.usesLineFragmentOrigin], context: nil)
        ctx.restoreGState()
    }

    /// macOS draws small text slightly heavier than iOS. On tape that's about a tenth of the ink, and thin strokes can
    /// drop out, so text gets a hairline edge, in head rows, that brings it to the same weight as from the Mac app.
    private static let textEdge = 0.15

    private static func thickened(_ text: NSAttributedString) -> NSAttributedString {
        guard text.length > 0, text.attribute(.strokeWidth, at: 0, effectiveRange: nil) == nil,
              let font = text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont else { return text }
        let heavier = NSMutableAttributedString(attributedString: text)
        // A negative width fills the letters as well as drawing their edges. It's a percentage of the font size.
        heavier.addAttribute(.strokeWidth, value: -textEdge / font.pointSize * 100, range: NSRange(location: 0, length: text.length))
        return heavier
    }

    static func font(family: String, bold: Bool, italic: Bool, size: Double) -> UIFont {
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        // A family that isn't installed (such as one from a Mac) falls back to the system font.
        let base = UIFont.fontNames(forFamilyName: family).isEmpty
            ? UIFont.systemFont(ofSize: size).fontDescriptor
            : UIFontDescriptor(fontAttributes: [.family: family])
        // A family without every style asked for keeps the ones it has.
        let styled = [traits, traits.intersection(.traitBold), traits.intersection(.traitItalic)]
            .lazy.compactMap { base.withSymbolicTraits($0) }.first
        return UIFont(descriptor: styled ?? base, size: size)
    }

    static func cgImage(from data: Data) -> CGImage? {
        guard let image = UIImage(data: data) else { return nil }
        guard image.imageOrientation != .up else { return image.cgImage }
        // Photos are often stored sideways with a note of which way is up; redraw them upright.
        return draw(image)
    }

    /// A symbol's shape, `pointSize` large, on a transparent background. Its colour is undefined.
    static func rasterize(symbol: UIImage, pointSize: Double, bold: Bool) -> CGImage? {
        let config = UIImage.SymbolConfiguration(pointSize: pointSize, weight: bold ? .bold : .regular)
            .applying(UIImage.SymbolConfiguration.preferringMonochrome())
        return symbol.withConfiguration(config).withTintColor(.black, renderingMode: .alwaysOriginal).cgImageRedrawn
    }

    static func systemSymbol(_ name: String) -> UIImage? { UIImage(systemName: name) }

    static func symbol(_ name: String, in bundle: Bundle) -> UIImage? { UIImage(named: name, in: bundle, with: nil) }

    fileprivate static func draw(_ image: UIImage) -> CGImage? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }.cgImage
    }
}

private extension UIImage {
    var cgImageRedrawn: CGImage? { Platform.draw(self) }
}
#endif
