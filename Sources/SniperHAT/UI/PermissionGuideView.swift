import SwiftUI

struct PermissionGuideView: View {
    @ObservedObject var permissions = PermissionService.shared
    let onDismiss: () -> Void

    var body: some View {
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
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Label("1. Click Open Screen Recording Settings below.", systemImage: "1.circle.fill")
                    Label("2. Enable SniperHAT in System Settings → Privacy & Security → Screen Recording.", systemImage: "2.circle.fill")
                    Label("3. If macOS prompts you to quit and reopen, reopen SniperHAT and try again.", systemImage: "3.circle.fill")
                }
                .font(.callout)
            }

            HStack {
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
                Button("Open Screen Recording Settings") {
                    permissions.requestScreenRecordingPermission()
                    permissions.openScreenRecordingSettings()
                }
                .buttonStyle(.borderedProminent)

                Button("Close", action: onDismiss)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}
