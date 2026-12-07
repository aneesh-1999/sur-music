import AppKit
import CoreGraphics
import Foundation

func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    // macOS icon padding & squircle
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.05, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(path)
    ctx.setFillColor(NSColor(red: 0.98, green: 0.14, blue: 0.24, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient fill inside squircle
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        NSColor(red: 1.00, green: 0.32, blue: 0.45, alpha: 1).cgColor,
        NSColor(red: 0.98, green: 0.14, blue: 0.24, alpha: 1).cgColor,
        NSColor(red: 0.72, green: 0.05, blue: 0.22, alpha: 1).cgColor
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    // Liquid Glass top specular highlight
    let highlightRect = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height * 0.5)
    let hColors = [
        NSColor.white.withAlphaComponent(0.30).cgColor,
        NSColor.white.withAlphaComponent(0.0).cgColor
    ] as CFArray
    if let hGrad = CGGradient(colorsSpace: colorSpace, colors: hColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            hGrad,
            start: CGPoint(x: highlightRect.midX, y: rect.maxY),
            end: CGPoint(x: highlightRect.midX, y: rect.midY),
            options: []
        )
    }

    // Inner glass rim
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.35).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.012))
    ctx.strokePath()

    // Musical double-note glyph (SF Symbol or crisp vector)
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: rect.width * 0.52, weight: .semibold)
    if let note = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig) {
        let tinted = NSImage(size: note.size)
        tinted.lockFocus()
        NSColor.white.set()
        let noteBounds = NSRect(origin: .zero, size: note.size)
        note.draw(in: noteBounds)
        noteBounds.fill(using: .sourceAtop)
        tinted.unlockFocus()

        let drawRect = NSRect(
            x: rect.midX - note.size.width / 2,
            y: rect.midY - note.size.height / 2,
            width: note.size.width,
            height: note.size.height
        )
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.25).cgColor)
        tinted.draw(in: drawRect)
        ctx.restoreGState()
    }

    ctx.restoreGState()
    image.unlockFocus()
    return image
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for spec in specs {
    let img = renderIcon(size: spec.px)
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: outDir.appendingPathComponent(spec.name))
    }
}
print("Generated iconset in \(outDir.path)")
