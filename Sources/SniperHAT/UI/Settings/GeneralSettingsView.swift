import SwiftUI

private final class GeneralSettingsViewModel: ObservableObject {
    @Published var loginItemMessage: String?
}

struct GeneralSettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var permissions = PermissionService.shared
    @StateObject private var viewModel = GeneralSettingsViewModel()

    private let visionLanguages: [String] = VisionOCREngine.supportedLanguages()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Start at Login", isOn: Binding(
                        get: { settings.startAtLogin },
                        set: { newValue in
                            settings.startAtLogin = newValue
                            viewModel.loginItemMessage = LoginItemService.shared.setEnabled(newValue)
                        }
                    ))
                    if let loginItemMessage = viewModel.loginItemMessage {
                        Text(loginItemMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }

                    Toggle("Play Sounds", isOn: $settings.playSounds)
                    Toggle("Show Recognized Text Notification", isOn: $settings.showRecognizedTextNotification)
                    Toggle("Show Menu Bar Icon", isOn: $settings.showMenuBarIcon)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Menu Bar Icon")
                        .font(.subheadline.weight(.semibold))
                    HStack(spacing: 10) {
                        ForEach(MenuBarIconStyle.allCases) { style in
                            Button {
                                settings.menuBarIconStyle = style
                            } label: {
                                VStack(spacing: 6) {
                                    Image(nsImage: MenuBarIconGenerator.statusIcon(style: style, watchModeActive: false))
                                        .renderingMode(.template)
                                        .frame(width: 28, height: 24)
                                    Text(style.displayName)
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(settings.menuBarIconStyle == style ? SniperHATTheme.accent.opacity(0.16) : Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(settings.menuBarIconStyle == style ? SniperHATTheme.accent : Color.clear, lineWidth: 1.5)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Recognition Language & Formatting")
                        .font(.subheadline.weight(.semibold))

                    Toggle("Fast Recognition (Recommended)", isOn: $settings.fastRecognition)
                    Text("Uses Apple Vision’s faster mode and skips language correction and automatic language detection during capture. Turn it off if you prefer higher recognition accuracy over speed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle("Automatic Language Detection", isOn: $settings.automaticLanguageDetection)
                        .disabled(settings.fastRecognition)

                    if settings.fastRecognition || !settings.automaticLanguageDetection {
                        Picker("Primary Language", selection: $settings.selectedVisionLanguage) {
                            ForEach(visionLanguages, id: \.self) { code in
                                Text(Locale.current.localizedString(forIdentifier: code) ?? code)
                                    .tag(code)
                            }
                        }
                    }

                    Toggle("Ignore Line Breaks", isOn: $settings.ignoreLineBreaks)

                    Picker("Table Detection", selection: $settings.tableDetectionMode) {
                        ForEach(TableDetectionMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }

                    Picker("Watch Mode Behavior", selection: $settings.watchModeBehavior) {
                        ForEach(WatchModeBehavior.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                }
            }

            GlassSectionCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Screen Recording Permission")
                            .font(.subheadline.weight(.semibold))
                        Text(permissions.hasScreenRecordingPermission
                             ? "Granted — SniperHAT can capture selected screen regions."
                             : "Not granted — required for screen text capture.")
                            .font(.caption)
                            .foregroundStyle(permissions.hasScreenRecordingPermission ? .green : .orange)
                    }
                    Spacer()
                    Button("Check / Open Settings") {
                        permissions.refreshStatus()
                        if !permissions.hasScreenRecordingPermission {
                            permissions.openScreenRecordingSettings()
                        }
                    }
                }
            }
        }
    }
}
