import SwiftUI

private final class HistoryViewModel: ObservableObject {
    @Published var searchQuery = ""
}

struct HistoryWindowView: View {
    @ObservedObject var history = HistoryService.shared
    @ObservedObject var settings = AppSettings.shared
    @StateObject private var viewModel = HistoryViewModel()

    private var filteredItems: [HistoryItem] {
        let q = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return history.items }
        return history.items.filter { $0.text.lowercased().contains(q) }
    }

    var body: some View {
        GeometryReader { geo in
            let shapes: [GlassShapeDescriptor] = [
                GlassShapeDescriptor(x: 10, y: 8, width: max(100, geo.size.width - 20), height: 48, radius: 12),
                GlassShapeDescriptor(x: 10, y: 66, width: max(100, geo.size.width - 20), height: max(120, geo.size.height - 102), radius: 14)
            ]

            ZStack {
                RefractiveGlassBackground(shapes: shapes)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Toggle("Enable History", isOn: Binding(
                            get: { settings.historyEnabled },
                            set: { newValue in
                                settings.historyEnabled = newValue
                                history.handleHistorySettingChanged(enabled: newValue)
                            }
                        ))
                        Spacer()
                        TextField("Search history…", text: $viewModel.searchQuery)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 210)
                            .disabled(!settings.historyEnabled)

                        Button("Delete History", role: .destructive) {
                            history.clearAll()
                        }
                        .disabled(history.items.isEmpty)
                    }
                    .padding(14)

                    Divider()
                        .opacity(0.4)

                    if !settings.historyEnabled {
                        VStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 32))
                                .foregroundStyle(.secondary)
                            Text("History is Disabled")
                                .font(.headline)
                            Text("SniperHAT does not store recognized text unless you enable History above. Never stores screenshots.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 340)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if filteredItems.isEmpty {
                        VStack(spacing: 8) {
                            Text(history.items.isEmpty ? "No captured text yet" : "No matches found")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                            Text("Stored locally at \(history.storageURL.path)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        List(filteredItems) { item in
                            HStack(alignment: .top, spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.text)
                                        .font(.body)
                                        .lineLimit(4)
                                        .textSelection(.enabled)
                                    HStack(spacing: 8) {
                                        Text(item.timestamp.formatted(date: .abbreviated, time: .shortened))
                                        Text("•")
                                        Text(item.sourceLabel)
                                    }
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Copy") {
                                    ClipboardService.shared.copyText(item.text)
                                    HUDToastController.shared.show(title: "Text copied", style: .success, duration: 1.4)
                                }
                                .controlSize(.small)
                            }
                            .padding(.vertical, 4)
                        }
                        .scrollContentBackground(.hidden)
                        .listStyle(.inset)
                    }

                    Divider()
                        .opacity(0.4)
                    HStack {
                        Text("Local storage only (no cloud sync). Text only — screenshots are never saved.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
            }
        }
        .frame(width: 560, height: 420)
    }
}
