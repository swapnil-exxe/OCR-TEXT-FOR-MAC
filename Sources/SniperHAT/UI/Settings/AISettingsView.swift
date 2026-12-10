import SwiftUI

struct AISettingsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.shield.fill")
                            .font(.title2)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("100% Local & Private by Default")
                                .font(.headline)
                            Text("No cloud AI, no accounts, and no telemetry.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text("SniperHAT performs all text recognition on-device using Apple Vision (or optional local Tesseract). Screen captures and recognized text are never sent to any external server.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Optional AI OCR & Post-Processing")
                        .font(.subheadline.weight(.semibold))
                    Text("Remote AI OCR and LLM text-rewriting are intentionally omitted in this release so your screen content is never transmitted externally without explicit consent. Apple Vision handles ordinary text recognition locally with zero API keys.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
