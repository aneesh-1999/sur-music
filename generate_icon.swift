import AppKit
import CoreGraphics
import Foundation

struct IconVariant {
    let id: String
    let topColor: NSColor
    let midColor: NSColor
    let bottomColor: NSColor
    let noteColor: NSColor
    let rimOpacity: CGFloat
}

let variants: [IconVariant] = [
    IconVariant(
        id: "obsidian_black",
        topColor: NSColor(red: 0.14, green: 0.14, blue: 0.17, alpha: 1),
        midColor: NSColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1),
        bottomColor: NSColor(red: 0.02, green: 0.02, blue: 0.03, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.24
    ),
    IconVariant(
        id: "pure_white",
        topColor: NSColor(red: 0.99, green: 0.99, blue: 1.00, alpha: 1),
        midColor: NSColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1),
        bottomColor: NSColor(red: 0.87, green: 0.88, blue: 0.91, alpha: 1),
        noteColor: NSColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1),
        rimOpacity: 0.55
    ),
    IconVariant(
        id: "electric_violet",
        topColor: NSColor(red: 0.58, green: 0.45, blue: 1.00, alpha: 1),
        midColor: NSColor(red: 0.49, green: 0.36, blue: 1.00, alpha: 1),
        bottomColor: NSColor(red: 0.28, green: 0.16, blue: 0.72, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.35
    ),
    IconVariant(
        id: "midnight_blue",
        topColor: NSColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1),
        midColor: NSColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 1),
        bottomColor: NSColor(red: 0.07, green: 0.15, blue: 0.42, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.32
    ),
    IconVariant(
        id: "graphite",
        topColor: NSColor(red: 0.36, green: 0.40, blue: 0.46, alpha: 1),
        midColor: NSColor(red: 0.24, green: 0.27, blue: 0.32, alpha: 1),
        bottomColor: NSColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.28
    ),
    IconVariant(
        id: "crimson",
        topColor: NSColor(red: 1.00, green: 0.32, blue: 0.45, alpha: 1),
        midColor: NSColor(red: 0.98, green: 0.14, blue: 0.24, alpha: 1),
        bottomColor: NSColor(red: 0.72, green: 0.05, blue: 0.22, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.35
    ),
    IconVariant(
        id: "emerald",
        topColor: NSColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1),
        midColor: NSColor(red: 0.06, green: 0.72, blue: 0.51, alpha: 1),
        bottomColor: NSColor(red: 0.02, green: 0.37, blue: 0.27, alpha: 1),
        noteColor: .white,
        rimOpacity: 0.32
    )
]

func renderIcon(size: Int, variant: IconVariant) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.05, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(path)
    ctx.setFillColor(variant.midColor.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let colors = [
        variant.topColor.cgColor,
        variant.midColor.cgColor,
        variant.bottomColor.cgColor
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    let highlightRect = CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height * 0.5)
    let hColors = [
        NSColor.white.withAlphaComponent(0.28).cgColor,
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

    ctx.addPath(path)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(variant.rimOpacity).cgColor)
    ctx.setLineWidth(max(1.5, s * 0.012))
    ctx.strokePath()

    let symbolConfig = NSImage.SymbolConfiguration(pointSize: rect.width * 0.52, weight: .semibold)
    if let note = NSImage(systemSymbolName: "music.note", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig) {
        let tinted = NSImage(size: note.size)
        tinted.lockFocus()
        variant.noteColor.set()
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
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.015), blur: s * 0.04, color: NSColor.black.withAlphaComponent(0.22).cgColor)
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

// Default iconset uses obsidian_black (B&W)
let defaultVariant = variants[0]
for spec in specs {
    let img = renderIcon(size: spec.px, variant: defaultVariant)
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: outDir.appendingPathComponent(spec.name))
    }
}

// Optional second argument: AppIcons directory for 512x512 variant PNGs
if CommandLine.arguments.count > 2 {
    let variantsDir = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    try FileManager.default.createDirectory(at: variantsDir, withIntermediateDirectories: true)
    for variant in variants {
        let img = renderIcon(size: 512, variant: variant)
        if let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try png.write(to: variantsDir.appendingPathComponent("\(variant.id).png"))
        }
    }
}
