import AppKit
import SwiftUI

struct ShortcutsSettingsView: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var shortcutService = ShortcutService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Capture → Clipboard")
                        .font(.subheadline.weight(.semibold))
                    ShortcutRow(action: .captureScreenToClipboard)
                    ShortcutRow(action: .captureClipboardToClipboard)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Capture Multiple Regions")
                        .font(.subheadline.weight(.semibold))
                    ShortcutRow(action: .multiRegionToClipboard)
                    ShortcutRow(action: .multiRegionToAutomation)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Capture → Automation")
                        .font(.subheadline.weight(.semibold))
                    ShortcutRow(action: .captureScreenToAutomation)
                    ShortcutRow(action: .captureClipboardToAutomation)
                }
            }

            GlassSectionCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Quick Action")
                        .font(.subheadline.weight(.semibold))
                    Picker("Option-Click Menu Bar Icon", selection: $settings.quickAction) {
                        ForEach(QuickActionBehavior.allCases) { behavior in
                            Text(behavior.displayName).tag(behavior)
                        }
                    }
                    Text("Trigger with ⌥+Click on the SniperHAT menu bar icon. Current action: \(settings.quickAction.displayName).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

@MainActor
private final class ShortcutRowViewModel: ObservableObject {
    @Published var isRecording = false
    @Published var conflictMessage: String?
    var monitor: Any?

    func toggleRecording(for action: ShortcutAction, settings: AppSettings, shortcutService: ShortcutService) {
        if isRecording {
            stopRecording()
        } else {
            startRecording(for: action, settings: settings, shortcutService: shortcutService)
        }
    }

    func startRecording(for action: ShortcutAction, settings: AppSettings, shortcutService: ShortcutService) {
        conflictMessage = nil
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { // Escape cancels recording
                self.stopRecording()
                return nil
            }
            let carbonMods = ShortcutService.carbonModifiers(from: event.modifierFlags)
            guard carbonMods != 0 else {
                self.conflictMessage = "Include at least one modifier key (⌘, ⌥, ⌃, or ⇧)."
                return nil
            }
            let combo = KeyCombo(keyCode: UInt32(event.keyCode), modifiers: carbonMods)
            if let conflict = ShortcutService.conflictDescription(for: combo, excluding: action, in: settings.shortcuts) {
                self.conflictMessage = conflict
                self.stopRecording()
                return nil
            }
            settings.shortcuts[action] = combo
            shortcutService.reloadAll(from: settings.shortcuts)
            self.stopRecording()
            return nil
        }
    }

    func stopRecording() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

private struct ShortcutRow: View {
    let action: ShortcutAction

    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var shortcutService = ShortcutService.shared
    @StateObject private var viewModel = ShortcutRowViewModel()

    private var currentCombo: KeyCombo? {
        settings.shortcuts[action]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(action.title)
                    .frame(width: 140, alignment: .leading)
                Spacer()

                Button {
                    viewModel.toggleRecording(for: action, settings: settings, shortcutService: shortcutService)
                } label: {
                    Text(buttonLabel)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .frame(minWidth: 150)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(viewModel.isRecording ? SniperHATTheme.accent.opacity(0.2) : Color.primary.opacity(0.06))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(viewModel.isRecording ? SniperHATTheme.accent : Color.primary.opacity(0.12), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                if currentCombo != nil {
                    Button {
                        settings.shortcuts.removeValue(forKey: action)
                        viewModel.conflictMessage = nil
                        shortcutService.reloadAll(from: settings.shortcuts)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear shortcut")
                }
            }

            if let error = viewModel.conflictMessage ?? shortcutService.registrationErrors[action] {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .onDisappear {
            viewModel.stopRecording()
        }
    }

    private var buttonLabel: String {
        if viewModel.isRecording {
            return "Press Shortcut…"
        }
        if let combo = currentCombo, !combo.isEmpty {
            return ShortcutService.format(combo)
        }
        return "Record Shortcut"
    }
}
