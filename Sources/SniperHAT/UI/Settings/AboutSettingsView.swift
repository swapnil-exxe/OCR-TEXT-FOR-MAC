import SwiftUI

struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 18) {
            GlassSectionCard {
                HStack(spacing: 16) {
                    if let appIcon = NSApp.applicationIconImage {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        Image(nsImage: MenuBarIconGenerator.statusIcon(style: .reticleHat, watchModeActive: false))
                            .renderingMode(.template)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 44, height: 44)
                            .foregroundStyle(SniperHATTheme.accent)
                            .padding(12)
                            .background(SniperHATTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("SniperHAT")
                            .font(.title2.weight(.bold))
                        Text("Version 1.0.0 — Native macOS Screen & Clipboard OCR")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Built with Swift, SwiftUI, ScreenCaptureKit, and Apple Vision.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Privacy Pledge")
                        .font(.subheadline.weight(.semibold))
                    Text("• Screen captures are held in memory only for the duration of OCR and discarded immediately.\n• History is disabled by default and stored locally only when enabled.\n• No analytics, crash reporters, or background network requests.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
