import Foundation
import ServiceManagement

@MainActor
final class LoginItemService {
    static let shared = LoginItemService()
    private init() {}

    var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    func setEnabled(_ enabled: Bool) -> String? {
        guard isBundledApp else {
            return "Start at Login requires running SniperHAT as a packaged .app bundle."
        }
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
            return nil
        } catch {
            return "Could not update Login Item: \(error.localizedDescription)"
        }
    }
}
