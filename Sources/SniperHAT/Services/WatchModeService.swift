import Combine
import CoreGraphics
import Foundation

@MainActor
final class WatchModeService: ObservableObject {
    static let shared = WatchModeService()

    @Published private(set) var isActive: Bool = false

    private var timer: Timer?
    private var lastSeenChangeCount: Int = 0
    private var lastProcessedFingerprint: String?
    private var onImageDetected: ((CGImage, String) -> Void)?

    private init() {}

    func start(onImageDetected: @escaping (CGImage, String) -> Void) {
        self.onImageDetected = onImageDetected
        self.lastSeenChangeCount = ClipboardService.shared.changeCount
        self.isActive = true

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollClipboard()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isActive = false
        onImageDetected = nil
    }

    private func pollClipboard() {
        guard isActive else { return }
        let currentCount = ClipboardService.shared.changeCount
        guard currentCount != lastSeenChangeCount else { return }
        lastSeenChangeCount = currentCount

        switch ClipboardService.shared.inspectImage() {
        case .image(let cgImage, let fingerprint):
            guard fingerprint != lastProcessedFingerprint else { return }
            lastProcessedFingerprint = fingerprint
            onImageDetected?(cgImage, fingerprint)
        case .textOnly, .emptyOrUnsupported:
            // Never overwrite text the user copied
            break
        }
    }
}
