import AppKit
import CoreGraphics

struct SelectedScreenRegion: Sendable {
    let displayID: CGDirectDisplayID
    /// Region in display-local points with top-left origin (ready for ScreenCaptureKit sourceRect)
    let displayLocalTopLeftRect: CGRect
    /// Display backing scale factor (e.g. 2.0 on Retina)
    let scaleFactor: CGFloat
    /// Screen frame in AppKit global coordinates (for reference)
    let screenFrame: CGRect
}

enum DisplayGeometry {
    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// Converts a selection rect in AppKit screen-local coordinates (bottom-left origin)
    /// into a `SelectedScreenRegion` with display-local top-left coordinates.
    static func makeRegion(
        localAppKitRect: CGRect,
        on screen: NSScreen
    ) -> SelectedScreenRegion? {
        guard let displayID = displayID(for: screen) else { return nil }
        let standardized = localAppKitRect.standardized
        guard standardized.width >= 4, standardized.height >= 4 else { return nil }

        // Pad outward by 2 pt (clamped to screen) so edge glyphs/ascenders are not clipped by 1px rounding
        let padded = standardized.insetBy(dx: -2, dy: -2)
        let topLeftY = screen.frame.height - padded.maxY
        let clampedX = max(0, min(padded.minX, screen.frame.width - 1))
        let clampedY = max(0, min(topLeftY, screen.frame.height - 1))
        let clampedW = min(padded.width, screen.frame.width - clampedX)
        let clampedH = min(padded.height, screen.frame.height - clampedY)

        guard clampedW >= 4, clampedH >= 4 else { return nil }

        return SelectedScreenRegion(
            displayID: displayID,
            displayLocalTopLeftRect: CGRect(x: clampedX, y: clampedY, width: clampedW, height: clampedH),
            scaleFactor: screen.backingScaleFactor,
            screenFrame: screen.frame
        )
    }
}
