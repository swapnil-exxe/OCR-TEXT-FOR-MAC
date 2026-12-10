import AppKit
import Carbon
import Combine
import Foundation

@MainActor
final class ShortcutService: ObservableObject {
    static let shared = ShortcutService()

    @Published private(set) var registrationErrors: [ShortcutAction: String] = [:]

    private var hotKeyRefs: [ShortcutAction: EventHotKeyRef] = [:]
    private var idToAction: [UInt32: ShortcutAction] = [:]
    private var eventHandlerRef: EventHandlerRef?
    private var handlerCallback: ((ShortcutAction) -> Void)?

    private init() {}

    func start(onTrigger: @escaping (ShortcutAction) -> Void) {
        self.handlerCallback = onTrigger
        installEventHandlerIfNeeded()
        reloadAll(from: AppSettings.shared.shortcuts)
    }

    func reloadAll(from shortcuts: [ShortcutAction: KeyCombo]) {
        unregisterAll()
        registrationErrors.removeAll()

        for (index, action) in ShortcutAction.allCases.enumerated() {
            guard let combo = shortcuts[action], !combo.isEmpty else { continue }
            let hotKeyID = EventHotKeyID(signature: FourCharCode(0x53484154), id: UInt32(index + 1)) // 'SHAT'
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                combo.keyCode,
                combo.modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[action] = ref
                idToAction[hotKeyID.id] = action
            } else {
                registrationErrors[action] = "Could not register shortcut (\(Self.format(combo))). It may be reserved by macOS or another app."
            }
        }
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        idToAction.removeAll()
    }

    static func conflictDescription(for combo: KeyCombo, excluding action: ShortcutAction, in existing: [ShortcutAction: KeyCombo]) -> String? {
        for (otherAction, otherCombo) in existing where otherAction != action {
            if otherCombo == combo {
                return "Already assigned to \(otherAction.title)."
            }
        }
        if isCommonSystemShortcut(combo) {
            return "Conflicts with a standard macOS shortcut. Choose another combination."
        }
        return nil
    }

    static func isCommonSystemShortcut(_ combo: KeyCombo) -> Bool {
        let cmd = UInt32(cmdKey)
        let shift = UInt32(shiftKey)
        let opt = UInt32(optionKey)
        let ctrl = UInt32(controlKey)

        // Cmd+Q (12), Cmd+W (13), Cmd+C (8), Cmd+V (9), Cmd+X (7), Cmd+A (0), Cmd+Z (6), Cmd+Space (49), Cmd+Tab (48)
        let cmdOnlyCodes: Set<UInt32> = [12, 13, 8, 9, 7, 0, 6, 49, 48]
        if combo.modifiers == cmd && cmdOnlyCodes.contains(combo.keyCode) {
            return true
        }
        // Cmd+Shift+3 (20), Cmd+Shift+4 (21), Cmd+Shift+5 (23)
        if combo.modifiers == (cmd | shift) && [20, 21, 23].contains(combo.keyCode) {
            return true
        }
        // Cmd+Opt+Esc (53)
        if combo.modifiers == (cmd | opt) && combo.keyCode == 53 {
            return true
        }
        // Ctrl+Cmd+Space (49)
        if combo.modifiers == (ctrl | cmd) && combo.keyCode == 49 {
            return true
        }
        return false
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        return carbon
    }

    static func format(_ combo: KeyCombo) -> String {
        guard !combo.isEmpty else { return "" }
        var result = ""
        if combo.modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if combo.modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if combo.modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if combo.modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += keyName(for: combo.keyCode)
        return result
    }

    static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`",
            51: "⌫", 53: "⎋",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
            103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return map[keyCode] ?? "Key(\(keyCode))"
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let userData, let eventRef else { return noErr }
                let service = Unmanaged<ShortcutService>.fromOpaque(userData).takeUnretainedValue()
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr, hotKeyID.signature == FourCharCode(0x53484154) {
                    MainActor.assumeIsolated {
                        if let action = service.idToAction[hotKeyID.id] {
                            service.handlerCallback?(action)
                        }
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }
}
