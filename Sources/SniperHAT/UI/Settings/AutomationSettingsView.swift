import SwiftUI

struct AutomationSettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var automation = AutomationService.shared

    private var urlValidationError: String? {
        AutomationService.validateURLSchemeTemplate(settings.urlSchemeTemplate)
    }

    private var urlPreview: String? {
        AutomationService.buildURL(
            from: settings.urlSchemeTemplate,
            text: "Hello SniperHAT",
            appendNewLine: settings.urlSchemeAppendNewLine
        )?.absoluteString
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Open Detected URLs")
                        .font(.subheadline.weight(.semibold))
                    Toggle("Open URLs detected in recognized text", isOn: $settings.openURLsInText)
                    Toggle("Open URLs from QR codes", isOn: $settings.openURLsFromQRCode)
                    Text("Off by default. When enabled, SniperHAT opens the first http/https URL found after copying text.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Trigger URL Scheme")
                        .font(.subheadline.weight(.semibold))
                    TextField("e.g. shortcuts://run-shortcut?name=MyNote&input={text}", text: $settings.urlSchemeTemplate)
                        .textFieldStyle(.roundedBorder)

                    if let urlValidationError {
                        Text(urlValidationError)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if let urlPreview {
                        Text("Example: \(urlPreview)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } else {
                        Text("Use {text} where captured text should be URL-encoded.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Toggle("Append New Line", isOn: $settings.urlSchemeAppendNewLine)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Run a macOS Shortcut")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button {
                            Task { await automation.refreshAppleShortcuts() }
                        } label: {
                            Label(automation.isLoadingShortcuts ? "Refreshing…" : "Refresh", systemImage: "arrow.clockwise")
                        }
                        .controlSize(.small)
                        .disabled(automation.isLoadingShortcuts)
                    }

                    Picker("Shortcut", selection: $settings.selectedAppleShortcutName) {
                        Text("None").tag("")
                        ForEach(automation.availableShortcuts, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }

                    if settings.selectedAppleShortcutName.isEmpty {
                        Text("Select a Shortcut from Apple's Shortcuts app to run after Capture → Automation. Recognized text is passed as input.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .task {
                if automation.availableShortcuts.isEmpty {
                    await automation.refreshAppleShortcuts()
                }
            }
        }
    }
}
