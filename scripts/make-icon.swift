// Renders Resources/AppIcon.icns and the iPhone app's icon from the SVG sources in Resources/Logo.
// Usage: swift scripts/make-icon.swift   (run from the repo root; needs macOS 14 or later)
import AppKit

let logo = URL(fileURLWithPath: "Resources/Logo")
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ svg: String, pixels: Int, to name: String) throws {
    guard let image = NSImage(contentsOf: logo.appendingPathComponent(svg)) else {
        throw NSError(domain: "make-icon", code: 1, userInfo: [NSLocalizedDescriptionKey: "can't read \(svg)"])
    }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
}

// The heavier-lined drawing keeps the outline readable at the two smallest pixel sizes.
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let svg = pixels <= 32 ? "icon-small.svg" : "icon.svg"
        try render(svg, pixels: pixels, to: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png")
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { exit(1) }
print("Wrote Resources/AppIcon.icns")

// The iPhone icon: one opaque 1024-pixel square. The App Store refuses icons with an alpha channel.
let iosIcon = URL(fileURLWithPath: "iOS/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
guard let mark = NSImage(contentsOf: logo.appendingPathComponent("icon-ios.svg")),
      let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(1) }
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
mark.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024))
try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: iosIcon)
print("Wrote \(iosIcon.relativePath)")
