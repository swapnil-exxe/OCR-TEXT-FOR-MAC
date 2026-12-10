#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetPath = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let size = NSSize(width: pixelSize, height: pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(origin: .zero, size: size)
    let s = CGFloat(pixelSize)
    let inset = s * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let corner = s * 0.22

    // Rounded squircle background
    let bgPath = NSBezierPath(roundedRect: cardRect, xRadius: corner, yRadius: corner)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.22, alpha: 1.0),
        NSColor(calibratedRed: 0.08, green: 0.22, blue: 0.42, alpha: 1.0),
        NSColor(calibratedRed: 0.12, green: 0.46, blue: 0.72, alpha: 1.0)
    ])!
    gradient.draw(in: bgPath, angle: -55)

    // Subtle glass rim highlight
    NSGraphicsContext.saveGraphicsState()
    bgPath.addClip()
    let glowRect = NSRect(x: s * 0.12, y: s * 0.52, width: s * 0.76, height: s * 0.42)
    let glow = NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.26),
        NSColor.white.withAlphaComponent(0.0)
    ])!
    glow.draw(in: NSBezierPath(ovalIn: glowRect), relativeCenterPosition: .zero)
    NSGraphicsContext.restoreGraphicsState()

    NSColor.white.withAlphaComponent(0.28).setStroke()
    bgPath.lineWidth = max(1.0, s * 0.018)
    bgPath.stroke()

    // SniperHAT emblem: crisp hat silhouette + precision reticle
    NSColor.white.setStroke()
    NSColor.white.setFill()
    let lw = max(1.5, s * 0.048)

    // Hat brim
    let brim = NSBezierPath()
    brim.move(to: NSPoint(x: s * 0.23, y: s * 0.48))
    brim.line(to: NSPoint(x: s * 0.77, y: s * 0.48))
    brim.lineWidth = lw
    brim.lineCapStyle = .round
    brim.stroke()

    // Hat crown
    let crown = NSBezierPath()
    crown.move(to: NSPoint(x: s * 0.34, y: s * 0.48))
    crown.line(to: NSPoint(x: s * 0.40, y: s * 0.69))
    crown.line(to: NSPoint(x: s * 0.50, y: s * 0.64))
    crown.line(to: NSPoint(x: s * 0.60, y: s * 0.69))
    crown.line(to: NSPoint(x: s * 0.66, y: s * 0.48))
    crown.lineWidth = lw
    crown.lineCapStyle = .round
    crown.lineJoinStyle = .round
    crown.stroke()

    // Cyan reticle crosshair below brim
    NSColor(calibratedRed: 0.35, green: 0.86, blue: 1.0, alpha: 1.0).setStroke()
    let reticle = NSBezierPath()
    reticle.move(to: NSPoint(x: s * 0.50, y: s * 0.25))
    reticle.line(to: NSPoint(x: s * 0.50, y: s * 0.39))
    reticle.move(to: NSPoint(x: s * 0.38, y: s * 0.32))
    reticle.line(to: NSPoint(x: s * 0.62, y: s * 0.32))
    reticle.lineWidth = max(1.2, s * 0.04)
    reticle.lineCapStyle = .round
    reticle.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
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

for (name, px) in specs {
    if let data = renderIcon(pixelSize: px) {
        let url = URL(fileURLWithPath: iconsetPath).appendingPathComponent(name)
        try data.write(to: url)
    }
}
