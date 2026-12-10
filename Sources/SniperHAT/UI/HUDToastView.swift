import AppKit
import QuartzCore
import SwiftUI

enum HUDStyle {
    case success
    case info
    case warning
    case error
}

@MainActor
final class HUDToastController {
    static let shared = HUDToastController()

    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?

    private init() {}

    func show(
        title: String,
        subtitle: String? = nil,
        style: HUDStyle = .success,
        duration: TimeInterval = 2.0,
        actionTitle: String? = nil,
        onAction: (() -> Void)? = nil
    ) {
        dismissWorkItem?.cancel()

        let view = HUDToastView(
            title: title,
            subtitle: subtitle,
            style: style,
            actionTitle: actionTitle,
            onAction: { [weak self] in
                self?.dismiss()
                onAction?()
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )

        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize
        let width = max(220, min(420, fitting.width + 8))
        let height = max(44, fitting.height)

        let mouseScreen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = mouseScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let origin = NSPoint(
            x: visibleFrame.midX - width / 2,
            y: visibleFrame.maxY - height - 28
        )

        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(origin: origin, size: NSSize(width: width, height: height)),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .transient]
            p.hidesOnDeactivate = false
            panel = p
        }

        let targetFrame = NSRect(origin: origin, size: NSSize(width: width, height: height))
        panel?.contentView = hosting

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel?.setFrame(targetFrame, display: true)
            panel?.alphaValue = 1
            panel?.orderFrontRegardless()
        } else {
            let startFrame = targetFrame.offsetBy(dx: 0, dy: 10)
            panel?.setFrame(startFrame, display: false)
            panel?.alphaValue = 0
            panel?.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.3, 1.0)
                panel?.animator().alphaValue = 1
                panel?.animator().setFrame(targetFrame, display: true)
            }
        }

        if duration > 0 {
            let work = DispatchWorkItem { [weak self] in
                self?.dismiss()
            }
            dismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
    }

    func dismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard let panel else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.orderOut(nil)
            return
        }
        let endFrame = panel.frame.offsetBy(dx: 0, dy: 6)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(endFrame, display: true)
        }, completionHandler: { [weak panel] in
            Task { @MainActor in
                panel?.orderOut(nil)
                panel?.alphaValue = 1
            }
        })
    }
}

private struct HUDToastView: View {
    let title: String
    let subtitle: String?
    let style: HUDStyle
    let actionTitle: String?
    let onAction: () -> Void
    let onDismiss: () -> Void

    private var iconName: String {
        switch style {
        case .success: return "checkmark.circle.fill"
        case .info: return "viewfinder"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    private var iconColor: Color {
        switch style {
        case .success: return .green
        case .info: return SniperHATTheme.accent
        case .warning: return .orange
        case .error: return .red
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(iconColor)
                .font(.system(size: 16, weight: .semibold))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            if let actionTitle {
                Spacer(minLength: 6)
                Button(actionTitle, action: onAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .onTapGesture {
            if actionTitle == nil {
                onDismiss()
            }
        }
    }
}
