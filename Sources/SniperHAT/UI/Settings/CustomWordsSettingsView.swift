import SwiftUI

struct CustomWordsSettingsView: View {
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Custom Vocabulary")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if !settings.customWordsText.isEmpty {
                            Button("Clear") {
                                settings.customWordsText = ""
                            }
                            .controlSize(.small)
                        }
                    }

                    TextEditor(text: $settings.customWordsText)
                        .font(.system(.body, design: .monospaced))
                        .frame(height: 180)
                        .padding(6)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                        )

                    Text("Enter comma-separated terms (names, product codes, technical symbols). Apple Vision uses these hints locally to improve recognition, though exact matches cannot be guaranteed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if !settings.customWordsList.isEmpty {
                        Text("\(settings.customWordsList.count) term\(settings.customWordsList.count == 1 ? "" : "s") active")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SniperHATTheme.accent)
                    }
                }
            }
        }
    }
}
