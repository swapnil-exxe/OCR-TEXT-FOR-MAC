import SwiftUI

struct PermissionGuideView: View {
    @ObservedObject var permissions = PermissionService.shared
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            RefractiveGlassBackground(shapes: [
                GlassShapeDescriptor(x: 16, y: 16, width: 488, height: 210, radius: 16)
            ])
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.dashed.badge.record")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(SniperHATTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Screen Recording Permission Required")
                            .font(.headline)
                        Text("SniperHAT captures only the region you select and processes text locally on your Mac.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                GlassSectionCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("1. Click Open Screen Recording Settings below and enable SniperHAT.", systemImage: "1.circle.fill")
                            .fixedSize(horizontal: false, vertical: true)
                        Label("2. If macOS already shows SniperHAT enabled from an earlier build, remove it with (-) and toggle it back on.", systemImage: "2.circle.fill")
                            .fixedSize(horizontal: false, vertical: true)
                        Label("3. Click Quit & Reopen below if macOS requires a restart for the permission to take effect.", systemImage: "3.circle.fill")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.callout)
                }

                HStack(spacing: 8) {
                    if permissions.hasScreenRecordingPermission {
                        Label("Permission Granted", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .font(.callout.weight(.medium))
                    } else {
                        Button("Refresh Status") {
                            permissions.refreshStatus()
                        }
                    }
                    Spacer()
                    Button("Quit & Reopen") {
                        relaunchApp()
                    }
                    Button("Open Settings") {
                        permissions.openScreenRecordingSettings()
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Close", action: onDismiss)
                }
            }
            .padding(20)
        }
        .frame(width: 540)
    }

    private func relaunchApp() {
        let appURL = Bundle.main.bundleURL
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-n", appURL.path]
        try? task.run()
        NSApp.terminate(nil)
    }
}
