import AppKit
import Foundation
@preconcurrency import UserNotifications

@MainActor
final class SoundAndNotificationService {
    static let shared = SoundAndNotificationService()

    private lazy var captureSuccessSound: NSSound? = {
        guard let url = Bundle.module.url(forResource: "capture_success", withExtension: "mp3") else {
            return nil
        }
        return NSSound(contentsOf: url, byReference: true)
    }()

    private init() {}

    func playSuccessSoundIfEnabled() {
        guard AppSettings.shared.playSounds else { return }
        if let sound = captureSuccessSound {
            sound.stop()
            sound.play()
            return
        }
        if NSSound(named: "Glass")?.play() != true {
            NSSound.beep()
        }
    }

    func playErrorSoundIfEnabled() {
        guard AppSettings.shared.playSounds else { return }
        NSSound(named: "Basso")?.play()
    }

    func sendSystemNotificationIfEnabled(recognizedText: String) {
        guard AppSettings.shared.showRecognizedTextNotification else { return }
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "SniperHAT — Text Copied"
            let preview = recognizedText.count > 140
                ? String(recognizedText.prefix(140)) + "…"
                : recognizedText
            content.body = preview
            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            center.add(request)
        }
    }
}
