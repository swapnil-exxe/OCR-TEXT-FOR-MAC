import SwiftUI

struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 16) {
            GlassSectionCard {
                HStack(spacing: 16) {
                    if let appIcon = NSApp.applicationIconImage {
                        Image(nsImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 68, height: 68)
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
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
                        Text("Created by Swapnil (@swapnil-exxe)")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("Copyright © 2026 Swapnil. All rights reserved.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Creator & Repository")
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 12) {
                        if let profileURL = URL(string: "https://github.com/swapnil-exxe") {
                            Link(destination: profileURL) {
                                Label("GitHub Profile (@swapnil-exxe)", systemImage: "person.crop.circle")
                            }
                            .buttonStyle(.bordered)
                        }
                        if let repoURL = URL(string: "https://github.com/swapnil-exxe/OCR-TEXT-FOR-MAC") {
                            Link(destination: repoURL) {
                                Label("SniperHAT Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Privacy & Ownership")
                        .font(.subheadline.weight(.semibold))
                    Text("• Screen captures are held in memory only during OCR and discarded immediately.\n• History is disabled by default and stored locally only when enabled.\n• No analytics, crash reporters, or background network requests.\n• SniperHAT name, logo, and source code are proprietary to Swapnil (@swapnil-exxe).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
