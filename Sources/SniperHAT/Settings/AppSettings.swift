import Foundation
import SwiftUI

enum TableDetectionMode: String, CaseIterable, Codable, Identifiable {
    case automatic = "automatic"
    case tabSeparated = "tabSeparated"
    case plainText = "plainText"
    case off = "off"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .tabSeparated: return "Preserve Rows & Columns (Tab-Separated)"
        case .plainText: return "Plain Text"
        case .off: return "Off"
        }
    }

    var shortName: String {
        switch self {
        case .automatic: return "Automatic"
        case .tabSeparated: return "Tab-Separated"
        case .plainText: return "Plain Text"
        case .off: return "Off"
        }
    }
}

enum MenuBarIconStyle: String, CaseIterable, Codable, Identifiable {
    case crosshairA = "crosshairA"
    case reticleHat = "reticleHat"
    case precisionFrame = "precisionFrame"
    case prismText = "prismText"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .crosshairA: return "Crosshair A"
        case .reticleHat: return "SniperHAT Reticle"
        case .precisionFrame: return "Precision Frame"
        case .prismText: return "Prism Text"
        }
    }
}

enum QuickActionBehavior: String, CaseIterable, Codable, Identifiable {
    case none = "none"
    case captureScreen = "captureScreen"
    case captureMultiRegion = "captureMultiRegion"
    case captureClipboard = "captureClipboard"
    case toggleWatchMode = "toggleWatchMode"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "Do Nothing"
        case .captureScreen: return "Capture Screen"
        case .captureMultiRegion: return "Capture Multiple Regions"
        case .captureClipboard: return "Capture from Clipboard"
        case .toggleWatchMode: return "Toggle Watch Mode"
        }
    }
}

enum WatchModeBehavior: String, CaseIterable, Codable, Identifiable {
    case askFirst = "askFirst"
    case copyAutomatically = "copyAutomatically"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .askFirst: return "Ask Before Copying"
        case .copyAutomatically: return "Copy Automatically"
        }
    }
}

enum ShortcutAction: String, CaseIterable, Codable, Identifiable {
    case captureScreenToClipboard = "captureScreenToClipboard"
    case captureClipboardToClipboard = "captureClipboardToClipboard"
    case multiRegionToClipboard = "multiRegionToClipboard"
    case multiRegionToAutomation = "multiRegionToAutomation"
    case captureScreenToAutomation = "captureScreenToAutomation"
    case captureClipboardToAutomation = "captureClipboardToAutomation"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .captureScreenToClipboard: return "From Screen"
        case .captureClipboardToClipboard: return "From Clipboard"
        case .multiRegionToClipboard: return "To Clipboard"
        case .multiRegionToAutomation: return "Run Automation"
        case .captureScreenToAutomation: return "From Screen"
        case .captureClipboardToAutomation: return "From Clipboard"
        }
    }
}

struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32 // Carbon modifier flags (cmdKey, optionKey, controlKey, shiftKey)

    var isEmpty: Bool { keyCode == 0 && modifiers == 0 }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // General
    @Published var startAtLogin: Bool {
        didSet { defaults.set(startAtLogin, forKey: Keys.startAtLogin) }
    }
    @Published var playSounds: Bool {
        didSet { defaults.set(playSounds, forKey: Keys.playSounds) }
    }
    @Published var showRecognizedTextNotification: Bool {
        didSet { defaults.set(showRecognizedTextNotification, forKey: Keys.showNotification) }
    }
    @Published var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon) }
    }
    @Published var menuBarIconStyle: MenuBarIconStyle {
        didSet { defaults.set(menuBarIconStyle.rawValue, forKey: Keys.menuBarIconStyle) }
    }

    // OCR
    @Published var fastRecognition: Bool {
        didSet { defaults.set(fastRecognition, forKey: Keys.fastRecognition) }
    }
    @Published var automaticLanguageDetection: Bool {
        didSet { defaults.set(automaticLanguageDetection, forKey: Keys.autoLanguage) }
    }
    @Published var selectedVisionLanguage: String {
        didSet { defaults.set(selectedVisionLanguage, forKey: Keys.visionLanguage) }
    }
    @Published var ignoreLineBreaks: Bool {
        didSet { defaults.set(ignoreLineBreaks, forKey: Keys.ignoreLineBreaks) }
    }
    @Published var tableDetectionMode: TableDetectionMode {
        didSet { defaults.set(tableDetectionMode.rawValue, forKey: Keys.tableDetectionMode) }
    }
    @Published var customWordsText: String {
        didSet { defaults.set(customWordsText, forKey: Keys.customWordsText) }
    }

    // Tesseract (optional local engine)
    @Published var useTesseractEngine: Bool {
        didSet { defaults.set(useTesseractEngine, forKey: Keys.useTesseractEngine) }
    }
    @Published var selectedTesseractLanguage: String {
        didSet { defaults.set(selectedTesseractLanguage, forKey: Keys.tesseractLanguage) }
    }

    // Watch Mode & History (opt-in)
    @Published var watchModeBehavior: WatchModeBehavior {
        didSet { defaults.set(watchModeBehavior.rawValue, forKey: Keys.watchModeBehavior) }
    }
    @Published var historyEnabled: Bool {
        didSet { defaults.set(historyEnabled, forKey: Keys.historyEnabled) }
    }

    // Shortcuts & Quick Action
    @Published var quickAction: QuickActionBehavior {
        didSet { defaults.set(quickAction.rawValue, forKey: Keys.quickAction) }
    }
    @Published var shortcuts: [ShortcutAction: KeyCombo] {
        didSet { saveShortcuts() }
    }

    // Automation (opt-in)
    @Published var openURLsInText: Bool {
        didSet { defaults.set(openURLsInText, forKey: Keys.openURLsInText) }
    }
    @Published var openURLsFromQRCode: Bool {
        didSet { defaults.set(openURLsFromQRCode, forKey: Keys.openURLsFromQRCode) }
    }
    @Published var urlSchemeTemplate: String {
        didSet { defaults.set(urlSchemeTemplate, forKey: Keys.urlSchemeTemplate) }
    }
    @Published var urlSchemeAppendNewLine: Bool {
        didSet { defaults.set(urlSchemeAppendNewLine, forKey: Keys.urlSchemeAppendNewLine) }
    }
    @Published var selectedAppleShortcutName: String {
        didSet { defaults.set(selectedAppleShortcutName, forKey: Keys.selectedAppleShortcutName) }
    }

    // Onboarding
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    var customWordsList: [String] {
        customWordsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private init() {
        self.startAtLogin = defaults.object(forKey: Keys.startAtLogin) as? Bool ?? false
        self.playSounds = defaults.object(forKey: Keys.playSounds) as? Bool ?? true
        self.showRecognizedTextNotification = defaults.object(forKey: Keys.showNotification) as? Bool ?? false
        self.showMenuBarIcon = defaults.object(forKey: Keys.showMenuBarIcon) as? Bool ?? true
        self.menuBarIconStyle = MenuBarIconStyle(rawValue: defaults.string(forKey: Keys.menuBarIconStyle) ?? "") ?? .reticleHat

        self.fastRecognition = defaults.object(forKey: Keys.fastRecognition) as? Bool ?? true
        self.automaticLanguageDetection = defaults.object(forKey: Keys.autoLanguage) as? Bool ?? false
        self.selectedVisionLanguage = defaults.string(forKey: Keys.visionLanguage) ?? "en-US"
        self.ignoreLineBreaks = defaults.object(forKey: Keys.ignoreLineBreaks) as? Bool ?? false
        self.tableDetectionMode = TableDetectionMode(rawValue: defaults.string(forKey: Keys.tableDetectionMode) ?? "") ?? .automatic
        self.customWordsText = defaults.string(forKey: Keys.customWordsText) ?? ""

        self.useTesseractEngine = defaults.object(forKey: Keys.useTesseractEngine) as? Bool ?? TesseractManager.shared.isTesseractInstalled
        self.selectedTesseractLanguage = defaults.string(forKey: Keys.tesseractLanguage) ?? "eng"

        self.watchModeBehavior = WatchModeBehavior(rawValue: defaults.string(forKey: Keys.watchModeBehavior) ?? "") ?? .askFirst
        self.historyEnabled = defaults.object(forKey: Keys.historyEnabled) as? Bool ?? false

        self.quickAction = QuickActionBehavior(rawValue: defaults.string(forKey: Keys.quickAction) ?? "") ?? .captureScreen

        self.openURLsInText = defaults.object(forKey: Keys.openURLsInText) as? Bool ?? false
        self.openURLsFromQRCode = defaults.object(forKey: Keys.openURLsFromQRCode) as? Bool ?? false
        self.urlSchemeTemplate = defaults.string(forKey: Keys.urlSchemeTemplate) ?? ""
        self.urlSchemeAppendNewLine = defaults.object(forKey: Keys.urlSchemeAppendNewLine) as? Bool ?? false
        self.selectedAppleShortcutName = defaults.string(forKey: Keys.selectedAppleShortcutName) ?? ""

        self.hasCompletedOnboarding = defaults.object(forKey: Keys.hasCompletedOnboarding) as? Bool ?? false

        self.shortcuts = Self.loadShortcuts(from: defaults)
    }

    private func saveShortcuts() {
        var rawDict: [String: Data] = [:]
        let encoder = JSONEncoder()
        for (action, combo) in shortcuts {
            if let data = try? encoder.encode(combo) {
                rawDict[action.rawValue] = data
            }
        }
        defaults.set(rawDict, forKey: Keys.shortcuts)
    }

    private static func loadShortcuts(from defaults: UserDefaults) -> [ShortcutAction: KeyCombo] {
        if let rawDict = defaults.dictionary(forKey: Keys.shortcuts) as? [String: Data] {
            var loaded: [ShortcutAction: KeyCombo] = [:]
            let decoder = JSONDecoder()
            for (key, data) in rawDict {
                if let action = ShortcutAction(rawValue: key),
                   let combo = try? decoder.decode(KeyCombo.self, from: data) {
                    loaded[action] = combo
                }
            }
            return loaded
        }
        // Default: Command + Shift + 2 (non-conflicting? Wait: Cmd+Shift+2 is not a system screenshot shortcut; Cmd+Shift+3/4/5 are. Or Option+Shift+S / Control+Shift+S).
        // Carbon: cmdKey = 256 (0x0100), shiftKey = 512 (0x0200), optionKey = 2048 (0x0800), controlKey = 4096 (0x1000)
        // Let's default Capture From Screen to Control+Shift+S (keyCode 1 = 'S', modifiers = 4096 + 512 = 4608) or Command+Shift+X (keyCode 7 = 'X', modifiers = 256 + 512 = 768) — Cmd+Shift+S is Save As in many apps, so Control+Option+S (4096+2048 = 6144, keyCode 1) or Cmd+Shift+2 (keyCode 19) is safer! Let's use Control+Shift+S (⌃⇧S) which doesn't conflict with macOS system shortcuts.
        return [
            .captureScreenToClipboard: KeyCombo(keyCode: 1, modifiers: 4096 | 512) // ⌃⇧S
        ]
    }

    private enum Keys {
        static let startAtLogin = "sniperhat.startAtLogin"
        static let playSounds = "sniperhat.playSounds"
        static let showNotification = "sniperhat.showNotification"
        static let showMenuBarIcon = "sniperhat.showMenuBarIcon"
        static let menuBarIconStyle = "sniperhat.menuBarIconStyle"
        static let autoLanguage = "sniperhat.autoLanguage"
        static let fastRecognition = "sniperhat.fastRecognition"
        static let visionLanguage = "sniperhat.visionLanguage"
        static let ignoreLineBreaks = "sniperhat.ignoreLineBreaks"
        static let tableDetectionMode = "sniperhat.tableDetectionMode"
        static let customWordsText = "sniperhat.customWordsText"
        static let useTesseractEngine = "sniperhat.useTesseractEngine"
        static let tesseractLanguage = "sniperhat.tesseractLanguage"
        static let watchModeBehavior = "sniperhat.watchModeBehavior"
        static let historyEnabled = "sniperhat.historyEnabled"
        static let quickAction = "sniperhat.quickAction"
        static let shortcuts = "sniperhat.shortcuts"
        static let openURLsInText = "sniperhat.openURLsInText"
        static let openURLsFromQRCode = "sniperhat.openURLsFromQRCode"
        static let urlSchemeTemplate = "sniperhat.urlSchemeTemplate"
        static let urlSchemeAppendNewLine = "sniperhat.urlSchemeAppendNewLine"
        static let selectedAppleShortcutName = "sniperhat.selectedAppleShortcutName"
        static let hasCompletedOnboarding = "sniperhat.hasCompletedOnboarding"
    }
}
