import AppKit
import CoreGraphics
import Foundation

@MainActor
final class PermissionService: ObservableObject {
    static let shared = PermissionService()

    @Published private(set) var hasScreenRecordingPermission: Bool = CGPreflightScreenCaptureAccess()

    private init() {}

    @discardableResult
    func refreshStatus() -> Bool {
        let granted = CGPreflightScreenCaptureAccess()
        hasScreenRecordingPermission = granted
        return granted
    }

    @discardableResult
    func requestScreenRecordingPermission() -> Bool {
        let granted = CGRequestScreenCaptureAccess()
        hasScreenRecordingPermission = granted
        return granted
    }

    func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
