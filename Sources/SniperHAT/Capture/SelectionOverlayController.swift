import AppKit
import SwiftUI

enum SelectionOutcome {
    case completed([SelectedScreenRegion])
    case cancelled
}

@MainActor
final class SelectionOverlayController {
    private var windows: [OverlayWindow] = []
    private var multiRegion: Bool = false
    private var capturedRegions: [SelectedScreenRegion] = []
    private var completion: ((SelectionOutcome) -> Void)?
    private var keyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var hudWindow: NSWindow?

    var isSelecting: Bool {
        !windows.isEmpty
    }

    func beginSelection(multiRegion: Bool, completion: @escaping (SelectionOutcome) -> Void) {
        cancelInternal(notify: false)

        self.multiRegion = multiRegion
        self.capturedRegions = []
        self.completion = completion

        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            completion(.cancelled)
            return
        }

        for screen in screens {
            let window = OverlayWindow(screen: screen, controller: self)
            windows.append(window)
            window.orderFrontRegardless()
        }

        // Make the window under the mouse cursor key so keyboard events work immediately
        let mouseLoc = NSEvent.mouseLocation
        if let activeWindow = windows.first(where: { $0.frame.contains(mouseLoc) }) ?? windows.first {
            activeWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        if multiRegion {
            showMultiRegionHUD(on: screens.first(where: { $0.frame.contains(mouseLoc) }) ?? screens[0])
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Escape
                self.cancel()
                return nil
            }
            if self.multiRegion {
                if event.keyCode == 36 || event.keyCode == 76 { // Return / Enter
                    self.finishMultiRegion()
                    return nil
                }
                if (event.keyCode == 51) || (event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "z") {
                    self.undoLastRegion()
                    return nil
                }
            }
            return event
        }

        // Fallback Escape monitor in case another app still holds key focus momentarily
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                Task { @MainActor [weak self] in
                    self?.cancel()
                }
            }
        }
    }

    func cancel() {
        cancelInternal(notify: true)
    }

    func finishMultiRegion() {
        let regions = capturedRegions
        let cb = completion
        cleanup()
        if regions.isEmpty {
            cb?(.cancelled)
        } else {
            cb?(.completed(regions))
        }
    }

    func undoLastRegion() {
        guard !capturedRegions.isEmpty else { return }
        capturedRegions.removeLast()
        for win in windows {
            win.overlayView.removeLastRegionIfNeeded()
        }
        updateMultiRegionHUD()
    }

    fileprivate func handleRegionSelected(_ rect: CGRect, on screen: NSScreen) {
        guard let region = DisplayGeometry.makeRegion(localAppKitRect: rect, on: screen) else {
            return
        }

        if multiRegion {
            capturedRegions.append(region)
            updateMultiRegionHUD()
        } else {
            let cb = completion
            cleanup()
            cb?(.completed([region]))
        }
    }

    fileprivate var currentRegionCount: Int {
        capturedRegions.count
    }

    private func cancelInternal(notify: Bool) {
        let cb = completion
        cleanup()
        if notify {
            cb?(.cancelled)
        }
    }

    private func cleanup() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if let gMonitor = globalKeyMonitor {
            NSEvent.removeMonitor(gMonitor)
            globalKeyMonitor = nil
        }
        hudWindow?.orderOut(nil)
        hudWindow = nil
        for win in windows {
            win.orderOut(nil)
        }
        windows.removeAll()
        completion = nil
    }

    private func showMultiRegionHUD(on screen: NSScreen) {
        let hudView = MultiRegionHUDView(
            count: capturedRegions.count,
            onUndo: { [weak self] in self?.undoLastRegion() },
            onFinish: { [weak self] in self?.finishMultiRegion() },
            onCancel: { [weak self] in self?.cancel() }
        )
        let hosting = NSHostingView(rootView: hudView)
        let size = CGSize(width: 440, height: 52)
        let origin = CGPoint(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.minY + 48
        )
        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentView = hosting
        panel.orderFrontRegardless()
        hudWindow = panel
    }

    private func updateMultiRegionHUD() {
        guard let panel = hudWindow else { return }
        let hudView = MultiRegionHUDView(
            count: capturedRegions.count,
            onUndo: { [weak self] in self?.undoLastRegion() },
            onFinish: { [weak self] in self?.finishMultiRegion() },
            onCancel: { [weak self] in self?.cancel() }
        )
        panel.contentView = NSHostingView(rootView: hudView)
    }
}

// MARK: - Overlay Window & View

private final class OverlayWindow: NSWindow {
    let overlayView: SelectionOverlayView

    init(screen: NSScreen, controller: SelectionOverlayController) {
        self.overlayView = SelectionOverlayView(screen: screen, controller: controller)
        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        self.level = .screenSaver
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.ignoresMouseEvents = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        self.contentView = overlayView
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class SelectionOverlayView: NSView {
    private let targetScreen: NSScreen
    private weak var controller: SelectionOverlayController?

    private var dragStart: CGPoint?
    private var currentDragRect: CGRect?
    private var committedRects: [CGRect] = []
    private var globalRegionIndices: [Int] = []

    init(screen: NSScreen, controller: SelectionOverlayController) {
        self.targetScreen = screen
        self.controller = controller
        super.init(frame: NSRect(origin: .zero, size: screen.frame.size))
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        dragStart = point
        currentDragRect = CGRect(origin: point, size: .zero)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let current = convert(event.locationInWindow, from: nil)
        currentDragRect = CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        )
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let rect = currentDragRect else { return }
        dragStart = nil
        currentDragRect = nil

        if rect.width >= 4, rect.height >= 4 {
            let nextIndex = (controller?.currentRegionCount ?? 0) + 1
            committedRects.append(rect)
            globalRegionIndices.append(nextIndex)
            needsDisplay = true
            controller?.handleRegionSelected(rect, on: targetScreen)
        } else {
            needsDisplay = true
        }
    }

    func removeLastRegionIfNeeded() {
        let totalRemaining = controller?.currentRegionCount ?? 0
        if let lastIndex = globalRegionIndices.last, lastIndex > totalRemaining {
            committedRects.removeLast()
            globalRegionIndices.removeLast()
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        // Subtle dark scrim across the screen
        NSColor.black.withAlphaComponent(0.24).setFill()
        bounds.fill()

        // Punch out & draw committed multi-region selections
        for (i, rect) in committedRects.enumerated() {
            drawSelectionBox(rect, badgeNumber: globalRegionIndices[i], isActive: false)
        }

        // Draw active drag selection
        if let active = currentDragRect, active.width >= 2, active.height >= 2 {
            drawSelectionBox(active, badgeNumber: nil, isActive: true)
            drawDimensionPill(for: active)
        }
    }

    private func drawSelectionBox(_ rect: CGRect, badgeNumber: Int?, isActive: Bool) {
        // Clear scrim inside selection so text remains 100% legible
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.compositingOperation = .copy
        NSColor.clear.setFill()
        rect.fill()
        NSGraphicsContext.restoreGraphicsState()

        // Outer dark halo for contrast on bright backgrounds
        let outerPath = NSBezierPath(rect: rect.insetBy(dx: -1, dy: -1))
        NSColor.black.withAlphaComponent(0.55).setStroke()
        outerPath.lineWidth = 1.5
        outerPath.stroke()

        // Crisp SniperHAT cyan-indigo accent border
        let accent = isActive
            ? NSColor(calibratedRed: 0.22, green: 0.78, blue: 0.96, alpha: 0.98)
            : NSColor(calibratedRed: 0.35, green: 0.65, blue: 1.0, alpha: 0.9)
        let innerPath = NSBezierPath(rect: rect)
        accent.setStroke()
        innerPath.lineWidth = isActive ? 2.0 : 1.5
        innerPath.stroke()

        if let badgeNumber {
            let badgeText = "\(badgeNumber)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .bold),
                .foregroundColor: NSColor.white
            ]
            let badgeRect = CGRect(x: rect.minX + 6, y: rect.maxY - 24, width: 20, height: 18)
            NSColor(calibratedRed: 0.14, green: 0.45, blue: 0.95, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: badgeRect, xRadius: 5, yRadius: 5).fill()
            let textSize = badgeText.size(withAttributes: attrs)
            badgeText.draw(
                at: CGPoint(
                    x: badgeRect.midX - textSize.width / 2,
                    y: badgeRect.midY - textSize.height / 2
                ),
                withAttributes: attrs
            )
        }
    }

    private func drawDimensionPill(for rect: CGRect) {
        let label = "\(Int(rect.width)) × \(Int(rect.height))" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = label.size(withAttributes: attrs)
        let pillWidth = size.width + 14
        let pillHeight = size.height + 8
        let pillY = rect.minY - pillHeight - 8 >= 8 ? rect.minY - pillHeight - 8 : rect.maxY + 8
        let pillX = min(max(8, rect.minX), bounds.width - pillWidth - 8)
        let pillRect = CGRect(x: pillX, y: pillY, width: pillWidth, height: pillHeight)

        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6).fill()
        label.draw(
            at: CGPoint(x: pillRect.minX + 7, y: pillRect.minY + 4),
            withAttributes: attrs
        )
    }
}

private struct MultiRegionHUDView: View {
    let count: Int
    let onUndo: () -> Void
    let onFinish: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "viewfinder")
                .foregroundStyle(.cyan)
                .font(.system(size: 14, weight: .semibold))

            Text(count == 0 ? "Drag to select regions" : "\(count) region\(count == 1 ? "" : "s") selected")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            Button("Undo", action: onUndo)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(count == 0)

            Button("Finish & Copy", action: onFinish)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(count == 0)

            Button("Cancel", action: onCancel)
                .buttonStyle(.borderless)
                .controlSize(.small)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
    }
}
