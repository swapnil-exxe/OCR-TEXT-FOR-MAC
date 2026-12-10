import AppKit
import Combine
import Foundation

@MainActor
final class AutomationService: ObservableObject {
    static let shared = AutomationService()

    @Published var availableShortcuts: [String] = []
    @Published var isLoadingShortcuts = false

    private init() {}

    func refreshAppleShortcuts() async {
        isLoadingShortcuts = true
        let names = await Task.detached(priority: .utility) { () -> [String] in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { return [] }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let raw = String(data: data, encoding: .utf8) ?? ""
                return raw
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            } catch {
                return []
            }
        }.value
        availableShortcuts = names
        isLoadingShortcuts = false
    }

    static func validateURLSchemeTemplate(_ template: String) -> String? {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.contains("://") || trimmed.contains(":") else {
            return "Enter a valid URL scheme such as myapp://capture?text={text}"
        }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("javascript:") || lower.hasPrefix("data:") || lower.hasPrefix("vbscript:") {
            return "Unsupported URL scheme."
        }
        guard trimmed.contains("{text}") else {
            return "Include {text} where the captured text should be inserted."
        }
        return nil
    }

    static func buildURL(from template: String, text: String, appendNewLine: Bool) -> URL? {
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, validateURLSchemeTemplate(trimmed) == nil else { return nil }
        let payload = appendNewLine ? text + "\n" : text
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?")
        let encoded = payload.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let resolved = trimmed.replacingOccurrences(of: "{text}", with: encoded)
        return URL(string: resolved)
    }

    func runPostCaptureAutomation(
        text: String,
        qrURLs: [URL],
        explicitAutomationRequested: Bool,
        settings: AppSettings
    ) async -> String? {
        var didRunAnything = false

        // 1. Open URLs from QR codes (if enabled)
        if settings.openURLsFromQRCode, let firstQR = qrURLs.first {
            NSWorkspace.shared.open(firstQR)
            didRunAnything = true
        }

        // 2. Open URLs detected in text (if enabled)
        if settings.openURLsInText, let detectedURL = Self.firstWebURL(in: text) {
            NSWorkspace.shared.open(detectedURL)
            didRunAnything = true
        }

        // 3. Trigger custom URL scheme (if configured)
        if !settings.urlSchemeTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let url = Self.buildURL(
                from: settings.urlSchemeTemplate,
                text: text,
                appendNewLine: settings.urlSchemeAppendNewLine
            ) {
                NSWorkspace.shared.open(url)
                didRunAnything = true
            } else if explicitAutomationRequested {
                return "Invalid URL scheme template. Check Settings → Automation."
            }
        }

        // 4. Run Apple Shortcut (if selected)
        let shortcutName = settings.selectedAppleShortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !shortcutName.isEmpty {
            let errorMsg = await runAppleShortcut(named: shortcutName, inputText: text)
            if let errorMsg {
                return errorMsg
            }
            didRunAnything = true
        }

        if explicitAutomationRequested && !didRunAnything {
            return "No automation is configured. Choose a macOS Shortcut or URL scheme in Settings → Automation."
        }
        return nil
    }

    private func runAppleShortcut(named name: String, inputText: String) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            let tempInput = FileManager.default.temporaryDirectory
                .appendingPathComponent("sniperhat_shortcut_\(UUID().uuidString).txt")
            defer { try? FileManager.default.removeItem(at: tempInput) }

            do {
                try inputText.write(to: tempInput, atomically: true, encoding: .utf8)
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
                process.arguments = ["run", name, "--input-path", tempInput.path]
                let errPipe = Pipe()
                process.standardError = errPipe
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    return "Shortcut '\(name)' failed: \(err.trimmingCharacters(in: .whitespacesAndNewlines))"
                }
                return nil
            } catch {
                return "Could not run Shortcut '\(name)': \(error.localizedDescription)"
            }
        }.value
    }

    static func firstWebURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = detector.matches(in: text, options: [], range: range)
        for match in matches {
            if let url = match.url,
               let scheme = url.scheme?.lowercased(),
               ["http", "https"].contains(scheme) {
                return url
            }
        }
        return nil
    }
}
