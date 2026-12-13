import AppKit
import CoreGraphics
import SwiftUI

@MainActor
final class CaptureReviewController: NSObject, NSWindowDelegate {
    static let shared = CaptureReviewController()

    private var window: NSWindow?
    private var retainedImage: CGImage?

    private override init() {
        super.init()
    }

    func show(
        text: String,
        image: CGImage?,
        layout: OCRContentLayout,
        averageConfidence: Float,
        onRetryHighAccuracy: @escaping @Sendable (CGImage) async throws -> String
    ) {
        retainedImage = image
        let model = CaptureReviewModel(text: text)

        let view = CaptureReviewView(
            model: model,
            hasImage: image != nil,
            layout: layout,
            averageConfidence: averageConfidence,
            onRetry: { [weak self] in
                guard let img = self?.retainedImage else { return nil }
                return try await onRetryHighAccuracy(img)
            },
            onCopyText: { updatedText in
                ClipboardService.shared.copyText(updatedText)
            },
            onCopyDiagram: { [weak self] in
                guard let img = self?.retainedImage else { return }
                ClipboardService.shared.copyImage(img)
            },
            onCopyBoth: { [weak self] updatedText in
                if let img = self?.retainedImage {
                    ClipboardService.shared.copyImageAndText(image: img, text: updatedText)
                } else {
                    ClipboardService.shared.copyText(updatedText)
                }
            },
            onClose: { [weak self] in
                self?.close()
            }
        )

        let hosting = NSHostingView(rootView: view)
        if let existing = window {
            existing.contentView = hosting
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 380),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = layout == .diagramOrChart ? "SniperHAT — Diagram & Text" : "SniperHAT — Review Capture"
        win.contentView = hosting
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = win
    }

    func close() {
        retainedImage = nil
        window?.close()
    }

    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor in
            self.retainedImage = nil
            self.window = nil
        }
    }
}

@MainActor
private final class CaptureReviewModel: ObservableObject {
    @Published var text: String
    @Published var isRetrying = false
    @Published var statusMessage: String?

    init(text: String) {
        self.text = text
    }
}

private struct CaptureReviewView: View {
    @ObservedObject var model: CaptureReviewModel

    let hasImage: Bool
    let layout: OCRContentLayout
    let averageConfidence: Float
    let onRetry: () async throws -> String?
    let onCopyText: (String) -> Void
    let onCopyDiagram: () -> Void
    let onCopyBoth: (String) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: layout == .diagramOrChart ? "chart.xyaxis.line" : "exclamationmark.triangle.fill")
                    .foregroundStyle(layout == .diagramOrChart ? Color.accentColor : Color.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(layout == .diagramOrChart
                        ? "Diagram / Chart Detected"
                        : "Low OCR Confidence (\(Int(round(averageConfidence * 100)))%)")
                        .font(.headline)
                    Text(layout == .diagramOrChart
                        ? "You can copy the extracted labels, the original diagram image, or both."
                        : "Some characters may be uncertain. Review or retry at higher accuracy before pasting.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            TextEditor(text: $model.text)
                .font(.system(.body, design: .monospaced))
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                )

            if let statusMessage = model.statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                if hasImage {
                    Button {
                        Task {
                            model.isRetrying = true
                            model.statusMessage = "Running higher-accuracy local OCR…"
                            do {
                                if let retried = try await onRetry(), !retried.isEmpty {
                                    model.text = retried
                                    model.statusMessage = "Updated using higher-accuracy local recognition."
                                } else {
                                    model.statusMessage = "Could not extract clearer text from the source image."
                                }
                            } catch {
                                model.statusMessage = error.localizedDescription
                            }
                            model.isRetrying = false
                        }
                    } label: {
                        if model.isRetrying {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Retry at Higher Accuracy")
                        }
                    }
                    .disabled(model.isRetrying)
                }

                Spacer()

                if layout == .diagramOrChart && hasImage {
                    Button("Copy Diagram") {
                        onCopyDiagram()
                        onClose()
                    }
                    Button("Copy Both") {
                        onCopyBoth(model.text)
                        onClose()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Copy Text") {
                        onCopyText(model.text)
                        onClose()
                    }
                } else {
                    Button("Copy Text") {
                        onCopyText(model.text)
                        onClose()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(16)
        .frame(minWidth: 460, minHeight: 320)
    }
}
