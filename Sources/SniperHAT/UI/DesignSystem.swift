import AppKit
import QuartzCore
import SwiftUI

enum SniperHATTheme {
    static let accent = Color(red: 0.22, green: 0.68, blue: 0.98)
    static let accentSecondary = Color(red: 0.38, green: 0.46, blue: 0.98)

    static var spring: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .linear(duration: 0.12)
            : .spring(response: 0.34, dampingFraction: 0.84)
    }

    static var glassBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.primary.opacity(0.04))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
    }
}

struct GlassSectionCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.24),
                                Color.white.opacity(0.07)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

@MainActor
final class AnimatedWindowDelegate: NSObject, NSWindowDelegate {
    private var isClosing = false

    static func present(_ window: NSWindow) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            window.alphaValue = 1
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let targetFrame = window.frame
        let startFrame = targetFrame.insetBy(dx: targetFrame.width * 0.025, dy: targetFrame.height * 0.025)
        window.setFrame(startFrame, display: false)
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
            window.animator().alphaValue = 1
            window.animator().setFrame(targetFrame, display: true)
        }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || isClosing {
            isClosing = false
            return true
        }
        isClosing = true
        let originalFrame = sender.frame
        let endFrame = originalFrame.insetBy(dx: originalFrame.width * 0.02, dy: originalFrame.height * 0.02)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sender.animator().alphaValue = 0
            sender.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak self, weak sender] in
            Task { @MainActor in
                guard let sender else { return }
                sender.orderOut(nil)
                sender.alphaValue = 1
                sender.setFrame(originalFrame, display: false)
                self?.isClosing = false
            }
        })
        return false
    }
}
