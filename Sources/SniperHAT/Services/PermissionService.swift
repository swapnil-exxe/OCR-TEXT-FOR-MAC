import AppKit
import Combine
import CoreGraphics
import Foundation
import ScreenCaptureKit

@MainActor
final class PermissionService: ObservableObject {
    static let shared = PermissionService()

    @Published private(set) var hasScreenRecordingPermission: Bool = CGPreflightScreenCaptureAccess()
    private var hasRequestedPromptThisSession = false
    private var activeObserver: NSObjectProtocol?

    private init() {
        activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshStatus()
            }
        }
    }

    @discardableResult
    func refreshStatus() -> Bool {
        let granted = CGPreflightScreenCaptureAccess()
        hasScreenRecordingPermission = granted
        return granted
    }

    @discardableResult
    func requestScreenRecordingPermissionIfNeeded() -> Bool {
        if refreshStatus() {
            return true
        }
        guard !hasRequestedPromptThisSession else {
            return false
        }
        hasRequestedPromptThisSession = true
        let granted = CGRequestScreenCaptureAccess()
        hasScreenRecordingPermission = granted
        return granted
    }

    @discardableResult
    func requestScreenRecordingPermission() -> Bool {
        hasRequestedPromptThisSession = true
        let granted = CGRequestScreenCaptureAccess()
        hasScreenRecordingPermission = granted
        return granted
    }

    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated static func isPermissionDeniedError(_ error: Error) -> Bool {
        let nsError = error as NSError
        // SCStreamError.userDeclined (-3801)
        if nsError.domain == SCStreamErrorDomain, nsError.code == -3801 {
            return true
        }
        return !CGPreflightScreenCaptureAccess()
    }
}
