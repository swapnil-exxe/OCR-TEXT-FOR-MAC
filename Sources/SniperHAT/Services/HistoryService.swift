import Combine
import Foundation

struct HistoryItem: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let timestamp: Date
    let sourceLabel: String
}

@MainActor
final class HistoryService: ObservableObject {
    static let shared = HistoryService()

    @Published private(set) var items: [HistoryItem] = []

    let storageURL: URL
    private let maxItems = 200

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("SniperHAT", isDirectory: true)
        self.storageURL = dir.appendingPathComponent("history.json")

        if AppSettings.shared.historyEnabled {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            load()
        }
    }

    func record(text: String, sourceLabel: String) {
        guard AppSettings.shared.historyEnabled else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Avoid consecutive duplicates
        if items.first?.text == trimmed {
            return
        }

        let item = HistoryItem(id: UUID(), text: trimmed, timestamp: Date(), sourceLabel: sourceLabel)
        items.insert(item, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        save()
    }

    func deleteItem(_ item: HistoryItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clearAll() {
        items.removeAll()
        try? FileManager.default.removeItem(at: storageURL)
    }

    func handleHistorySettingChanged(enabled: Bool) {
        if enabled {
            load()
        } else {
            items.removeAll()
            try? FileManager.default.removeItem(at: storageURL)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([HistoryItem].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        guard AppSettings.shared.historyEnabled else { return }
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
