import SwiftUI

@main
struct SniperHATApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            SettingsWindowView()
        }
    }
}
