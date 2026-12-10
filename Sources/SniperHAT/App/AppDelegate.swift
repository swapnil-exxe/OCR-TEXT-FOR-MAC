import AppKit
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        AppState.shared.bootstrap()
        setupStatusItemIfNeeded()
        observeSettings()
    }

    func applicationWillTerminate(_ notification: Notification) {
        WatchModeService.shared.stop()
        ShortcutService.shared.unregisterAll()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppState.shared.showSettings()
        return true
    }

    private func observeSettings() {
        AppSettings.shared.$showMenuBarIcon
            .receive(on: RunLoop.main)
            .sink { [weak self] show in
                if show {
                    self?.setupStatusItemIfNeeded()
                } else {
                    self?.removeStatusItem()
                }
            }
            .store(in: &cancellables)

        AppSettings.shared.$menuBarIconStyle
            .combineLatest(WatchModeService.shared.$isActive)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                self?.updateStatusIcon()
            }
            .store(in: &cancellables)
    }

    private func setupStatusItemIfNeeded() {
        guard AppSettings.shared.showMenuBarIcon else { return }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.target = self
                button.action = #selector(statusItemClicked(_:))
                button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            statusItem = item
        }
        updateStatusIcon()
    }

    private func removeStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        button.image = MenuBarIconGenerator.statusIcon(
            style: AppSettings.shared.menuBarIconStyle,
            watchModeActive: WatchModeService.shared.isActive
        )
        button.toolTip = WatchModeService.shared.isActive
            ? "SniperHAT (Watch Mode Active)"
            : "SniperHAT — Screen & Clipboard OCR"
    }

    @objc private func statusItemClicked(_ sender: AnyObject?) {
        if let event = NSApp.currentEvent, event.modifierFlags.contains(.option),
           AppSettings.shared.quickAction != .none {
            AppState.shared.handleQuickAction()
            return
        }

        let menu = buildMenu()
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let captureItem = NSMenuItem(title: "Capture Text", action: #selector(captureTextAction), keyEquivalent: "")
        captureItem.target = self
        if let combo = AppSettings.shared.shortcuts[.captureScreenToClipboard] {
            applyShortcutDisplay(combo, to: captureItem)
        }
        menu.addItem(captureItem)

        let multiItem = NSMenuItem(title: "Capture Multiple Regions", action: #selector(captureMultiRegionAction), keyEquivalent: "")
        multiItem.target = self
        if let combo = AppSettings.shared.shortcuts[.multiRegionToClipboard] {
            applyShortcutDisplay(combo, to: multiItem)
        }
        menu.addItem(multiItem)

        let autoItem = NSMenuItem(title: "Capture & Run Automation", action: #selector(captureAutomationAction), keyEquivalent: "")
        autoItem.target = self
        if let combo = AppSettings.shared.shortcuts[.captureScreenToAutomation] {
            applyShortcutDisplay(combo, to: autoItem)
        }
        menu.addItem(autoItem)

        let clipboardItem = NSMenuItem(title: "Capture from Clipboard", action: #selector(captureClipboardAction), keyEquivalent: "")
        clipboardItem.target = self
        if let combo = AppSettings.shared.shortcuts[.captureClipboardToClipboard] {
            applyShortcutDisplay(combo, to: clipboardItem)
        }
        menu.addItem(clipboardItem)

        let watchTitle = WatchModeService.shared.isActive ? "Stop Watch Mode" : "Start Watch Mode"
        let watchItem = NSMenuItem(title: watchTitle, action: #selector(toggleWatchModeAction), keyEquivalent: "")
        watchItem.target = self
        menu.addItem(watchItem)

        // History submenu
        let historyItem = NSMenuItem(title: "History", action: nil, keyEquivalent: "")
        let historySubmenu = NSMenu()
        if AppSettings.shared.historyEnabled {
            let recent = Array(HistoryService.shared.items.prefix(8))
            if recent.isEmpty {
                let empty = NSMenuItem(title: "No captures yet", action: nil, keyEquivalent: "")
                empty.isEnabled = false
                historySubmenu.addItem(empty)
            } else {
                for entry in recent {
                    let label = entry.text.replacingOccurrences(of: "\n", with: " ")
                    let title = label.count > 44 ? String(label.prefix(44)) + "…" : label
                    let item = NSMenuItem(title: title, action: #selector(copyHistoryItemAction(_:)), keyEquivalent: "")
                    item.target = self
                    item.representedObject = entry.text
                    historySubmenu.addItem(item)
                }
            }
            historySubmenu.addItem(.separator())
            let showAll = NSMenuItem(title: "Show All…", action: #selector(showHistoryAction), keyEquivalent: "")
            showAll.target = self
            historySubmenu.addItem(showAll)
        } else {
            let disabled = NSMenuItem(title: "History is Off — Open History…", action: #selector(showHistoryAction), keyEquivalent: "")
            disabled.target = self
            historySubmenu.addItem(disabled)
        }
        historyItem.submenu = historySubmenu
        menu.addItem(historyItem)

        menu.addItem(.separator())

        let lineBreaksItem = NSMenuItem(title: "Ignore Line Breaks", action: #selector(toggleIgnoreLineBreaksAction), keyEquivalent: "")
        lineBreaksItem.target = self
        lineBreaksItem.state = AppSettings.shared.ignoreLineBreaks ? .on : .off
        menu.addItem(lineBreaksItem)

        let tableItem = NSMenuItem(title: "Table Detection", action: nil, keyEquivalent: "")
        let tableSubmenu = NSMenu()
        for mode in TableDetectionMode.allCases {
            let modeItem = NSMenuItem(title: mode.shortName, action: #selector(selectTableModeAction(_:)), keyEquivalent: "")
            modeItem.target = self
            modeItem.representedObject = mode.rawValue
            modeItem.state = AppSettings.shared.tableDetectionMode == mode ? .on : .off
            tableSubmenu.addItem(modeItem)
        }
        tableItem.submenu = tableSubmenu
        menu.addItem(tableItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let aboutItem = NSMenuItem(title: "About SniperHAT", action: #selector(openSettingsAction), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        let quitItem = NSMenuItem(title: "Quit SniperHAT", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func applyShortcutDisplay(_ combo: KeyCombo, to item: NSMenuItem) {
        let formatted = ShortcutService.format(combo)
        if !formatted.isEmpty {
            item.title = "\(item.title)  (\(formatted))"
        }
    }

    @objc private func captureTextAction() {
        AppState.shared.startScreenCapture(multiRegion: false, runAutomation: false)
    }

    @objc private func captureMultiRegionAction() {
        AppState.shared.startScreenCapture(multiRegion: true, runAutomation: false)
    }

    @objc private func captureAutomationAction() {
        AppState.shared.startScreenCapture(multiRegion: false, runAutomation: true)
    }

    @objc private func captureClipboardAction() {
        AppState.shared.captureFromClipboard(runAutomation: false)
    }

    @objc private func toggleWatchModeAction() {
        AppState.shared.toggleWatchMode()
    }

    @objc private func copyHistoryItemAction(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        ClipboardService.shared.copyText(text)
        HUDToastController.shared.show(title: "Text copied", style: .success, duration: 1.5)
    }

    @objc private func showHistoryAction() {
        AppState.shared.showHistory()
    }

    @objc private func toggleIgnoreLineBreaksAction() {
        AppSettings.shared.ignoreLineBreaks.toggle()
    }

    @objc private func selectTableModeAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = TableDetectionMode(rawValue: raw) else { return }
        AppSettings.shared.tableDetectionMode = mode
    }

    @objc private func openSettingsAction() {
        AppState.shared.showSettings()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }
}
