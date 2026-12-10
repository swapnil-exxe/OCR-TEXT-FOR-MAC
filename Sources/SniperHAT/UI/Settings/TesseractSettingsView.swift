import SwiftUI

private final class TesseractViewModel: ObservableObject {
    @Published var searchQuery = ""
}

struct TesseractSettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var manager = TesseractManager.shared
    @StateObject private var viewModel = TesseractViewModel()

    private var filteredPacks: [TesseractLanguagePack] {
        let q = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return TesseractLanguageCatalog.all }
        return TesseractLanguageCatalog.all.filter {
            $0.name.lowercased().contains(q) || $0.code.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Use Tesseract OCR (Optional Local Engine)", isOn: $settings.useTesseractEngine)
                    Text("Apple Vision is the default and handles most languages offline. Enable Tesseract for specialized languages not covered by Apple Vision. Downloading language packs uses the internet; OCR afterward runs locally.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if !manager.isTesseractInstalled {
                        Text("Tesseract CLI not found at /opt/homebrew/bin/tesseract or /usr/local/bin/tesseract. Install via Homebrew (`brew install tesseract`) to run Tesseract OCR.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else if settings.useTesseractEngine {
                        Picker("Active Tesseract Language", selection: $settings.selectedTesseractLanguage) {
                            ForEach(TesseractLanguageCatalog.all.filter { manager.installedCodes.contains($0.code) }) { pack in
                                Text("\(pack.name) (\(pack.code))").tag(pack.code)
                            }
                        }
                        if manager.installedCodes.isEmpty {
                            Text("Download at least one language pack below.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            if let err = manager.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Language Packs")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        TextField("Search languages…", text: $viewModel.searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 200)
                    }

                    List(filteredPacks) { pack in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(pack.name)
                                    .font(.body)
                                Text(pack.code)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            if manager.downloadingCode == pack.code {
                                ProgressView(value: manager.downloadProgress)
                                    .frame(width: 80)
                            } else if manager.installedCodes.contains(pack.code) {
                                Label("Installed", systemImage: "checkmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                                Button("Remove") {
                                    manager.removePack(pack)
                                }
                                .controlSize(.small)
                            } else {
                                Button("Download") {
                                    Task { await manager.downloadPack(pack) }
                                }
                                .controlSize(.small)
                                .disabled(manager.downloadingCode != nil)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(height: 190)
                    .listStyle(.inset)
                }
            }
        }
    }
}
