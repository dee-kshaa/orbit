import AppKit
import Carbon.HIToolbox
import os

struct KeyboardShortcut: Codable, Equatable {
    var keyCode: UInt32 = UInt32(kVK_Space)
    var carbonModifiers: UInt32 = UInt32(optionKey)
    var label: String = "⌥ Space"
}

enum ShortcutPreferences {
    private static let key = "orbit.keyboardShortcut"
    static let changedNotification = Notification.Name("OrbitShortcutChanged")
    static var current: KeyboardShortcut {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(KeyboardShortcut.self, from: data) else { return .init() }
        return value
    }
    static func save(_ shortcut: KeyboardShortcut) {
        guard let data = try? JSONEncoder().encode(shortcut) else { return }
        UserDefaults.standard.set(data, forKey: key)
        NotificationCenter.default.post(name: changedNotification, object: nil)
    }
    static var lastRegistrationFailed: Bool {
        get { UserDefaults.standard.bool(forKey: "orbit.shortcutRegistrationFailed") }
        set { UserDefaults.standard.set(newValue, forKey: "orbit.shortcutRegistrationFailed") }
    }
}

final class GlobalShortcutManager {
    private let logger = Logger(subsystem: "com.orbit.launcher", category: "shortcut")
    private let onPress: () -> Void
    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private let hotKeyID = EventHotKeyID(signature: OSType(0x4F524254), id: 1)

    init(onPress: @escaping () -> Void) { self.onPress = onPress }

    @discardableResult
    func register(_ shortcut: KeyboardShortcut) -> Bool {
        unregister()
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let manager = Unmanaged<GlobalShortcutManager>.fromOpaque(userData).takeUnretainedValue()
            manager.logger.info("Global shortcut event received")
            manager.onPress()
            return noErr
        }, 1, &eventType, selfPointer, &eventHandler)
        guard installStatus == noErr else {
            logger.error("Could not install Carbon hotkey event handler: \(installStatus)")
            return false
        }
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &hotKey)
        if status != noErr {
            logger.error("RegisterEventHotKey failed with status \(status)")
            if let eventHandler { RemoveEventHandler(eventHandler); self.eventHandler = nil }
            return false
        }
        logger.info("Global shortcut registered: keyCode=\(shortcut.keyCode), modifiers=\(shortcut.carbonModifiers)")
        return true
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey); self.hotKey = nil }
        if let eventHandler { RemoveEventHandler(eventHandler); self.eventHandler = nil }
    }

    deinit { unregister() }
}
