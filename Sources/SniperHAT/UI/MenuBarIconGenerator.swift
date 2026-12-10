import AppKit

enum MenuBarIconGenerator {
    static func statusIcon(style: MenuBarIconStyle, watchModeActive: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.labelColor.setStroke()
            NSColor.labelColor.setFill()

            switch style {
            case .reticleHat:
                drawReticleHat(in: rect)
            case .crosshairA:
                drawCrosshairA(in: rect)
            case .precisionFrame:
                drawPrecisionFrame(in: rect)
            case .prismText:
                drawPrismText(in: rect)
            }

            if watchModeActive {
                let dotRect = NSRect(x: rect.maxX - 5, y: rect.minY + 1, width: 4.5, height: 4.5)
                NSColor.systemTeal.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }

            return true
        }
        image.isTemplate = !watchModeActive
        return image
    }

    private static func drawReticleHat(in rect: NSRect) {
        // Original SniperHAT emblem: precision crosshair brackets + stylized hat brim/crown
        let brim = NSBezierPath()
        brim.move(to: NSPoint(x: 2.5, y: 7.5))
        brim.line(to: NSPoint(x: 17.5, y: 7.5))
        brim.lineWidth = 1.6
        brim.lineCapStyle = .round
        brim.stroke()

        let crown = NSBezierPath()
        crown.move(to: NSPoint(x: 5.5, y: 7.5))
        crown.line(to: NSPoint(x: 7.2, y: 13.5))
        crown.line(to: NSPoint(x: 10.0, y: 12.2))
        crown.line(to: NSPoint(x: 12.8, y: 13.5))
        crown.line(to: NSPoint(x: 14.5, y: 7.5))
        crown.lineWidth = 1.5
        crown.lineJoinStyle = .round
        crown.lineCapStyle = .round
        crown.stroke()

        // Precision reticle tick below
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x: 10, y: 2.5))
        tick.line(to: NSPoint(x: 10, y: 5.5))
        tick.move(to: NSPoint(x: 6.5, y: 4.0))
        tick.line(to: NSPoint(x: 13.5, y: 4.0))
        tick.lineWidth = 1.3
        tick.lineCapStyle = .round
        tick.stroke()
    }

    private static func drawCrosshairA(in rect: NSRect) {
        let circle = NSBezierPath(ovalIn: NSRect(x: 4, y: 3, width: 12, height: 12))
        circle.lineWidth = 1.5
        circle.stroke()

        let ticks = NSBezierPath()
        ticks.move(to: NSPoint(x: 10, y: 1))
        ticks.line(to: NSPoint(x: 10, y: 4.2))
        ticks.move(to: NSPoint(x: 10, y: 13.8))
        ticks.line(to: NSPoint(x: 10, y: 17))
        ticks.move(to: NSPoint(x: 2, y: 9))
        ticks.line(to: NSPoint(x: 5.2, y: 9))
        ticks.move(to: NSPoint(x: 14.8, y: 9))
        ticks.line(to: NSPoint(x: 18, y: 9))
        ticks.lineWidth = 1.5
        ticks.lineCapStyle = .round
        ticks.stroke()
    }

    private static func drawPrecisionFrame(in rect: NSRect) {
        let path = NSBezierPath()
        let l: CGFloat = 3.5, r: CGFloat = 16.5, b: CGFloat = 2.5, t: CGFloat = 15.5, s: CGFloat = 4.0
        // Top-left
        path.move(to: NSPoint(x: l, y: t - s)); path.line(to: NSPoint(x: l, y: t)); path.line(to: NSPoint(x: l + s, y: t))
        // Top-right
        path.move(to: NSPoint(x: r - s, y: t)); path.line(to: NSPoint(x: r, y: t)); path.line(to: NSPoint(x: r, y: t - s))
        // Bottom-right
        path.move(to: NSPoint(x: r, y: b + s)); path.line(to: NSPoint(x: r, y: b)); path.line(to: NSPoint(x: r - s, y: b))
        // Bottom-left
        path.move(to: NSPoint(x: l + s, y: b)); path.line(to: NSPoint(x: l, y: b)); path.line(to: NSPoint(x: l, y: b + s))
        path.lineWidth = 1.6
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()

        let text = "T" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
            .foregroundColor: NSColor.labelColor
        ]
        let sz = text.size(withAttributes: attrs)
        text.draw(at: NSPoint(x: rect.midX - sz.width / 2, y: rect.midY - sz.height / 2), withAttributes: attrs)
    }

    private static func drawPrismText(in rect: NSRect) {
        let str = "SH" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .heavy),
            .foregroundColor: NSColor.labelColor
        ]
        let sz = str.size(withAttributes: attrs)
        let box = NSRect(x: 2, y: 2.5, width: 16, height: 13)
        let border = NSBezierPath(roundedRect: box, xRadius: 3.5, yRadius: 3.5)
        border.lineWidth = 1.4
        border.stroke()
        str.draw(at: NSPoint(x: box.midX - sz.width / 2, y: box.midY - sz.height / 2), withAttributes: attrs)
    }
}
