import AppKit
import os
import SwiftUI

@main
@MainActor
enum OrbitMain {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "com.orbit.launcher", category: "finder-handoff")
    private var statusItem: NSStatusItem!
    private var hotKeyManager: GlobalShortcutManager!
    private var settingsWindow: NSWindow?
    private var shortcutObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        RadialMenuController.shared.prepare()
        installStatusItem()
        hotKeyManager = GlobalShortcutManager { RadialMenuController.shared.toggle() }
        let registration = hotKeyManager.register(ShortcutPreferences.current)
        ShortcutPreferences.lastRegistrationFailed = !registration
        shortcutObserver = NotificationCenter.default.addObserver(forName: ShortcutPreferences.changedNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let succeeded = self.hotKeyManager.register(ShortcutPreferences.current)
                ShortcutPreferences.lastRegistrationFailed = !succeeded
            }
        }
    }

    private func installStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: "Orbit")
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Open Orbit", action: #selector(openOrbit), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Orbit", action: #selector(quit), keyEquivalent: "q"))
        menu.items.forEach { $0.target = self }
        statusItem.menu = menu
    }

    @objc private func openOrbit() { RadialMenuController.shared.toggle() }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Orbit Settings"
            window.center()
            window.contentView = NSHostingView(rootView: SettingsView())
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func application(_ application: NSApplication, open url: URL) {
        handleFinderURL(url)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(handleFinderURL)
    }

    private func handleFinderURL(_ url: URL) {
        logger.info("Received Finder handoff URL: scheme=\(url.scheme ?? "none"), host=\(url.host ?? "none")")
        guard url.scheme == "orbit", url.host == "finder" else {
            logger.error("Rejected Finder handoff URL because its scheme or host did not match")
            return
        }
        let bookmarks = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.filter { $0.name == "bookmark" }.compactMap(\.value) ?? []
        logger.info("Finder handoff contains \(bookmarks.count) bookmark(s)")
        guard !bookmarks.isEmpty, bookmarks.count <= 50 else {
            logger.error("Rejected Finder handoff due to invalid bookmark count")
            return
        }
        let files = bookmarks.compactMap { encoded -> URL? in
            guard let data = Data(base64Encoded: encoded) else { return nil }
            var stale = false
            guard let resolved = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale),
                  resolved.isFileURL, FileManager.default.fileExists(atPath: resolved.path) else { return nil }
            return resolved
        }
        logger.info("Resolved \(files.count) file URL(s) from Finder handoff")
        guard !files.isEmpty else {
            logger.error("Rejected Finder handoff because no bookmark resolved to an existing file")
            return
        }
        RadialMenuController.shared.present(contextOverride: ContextDetectionEngine().context(forFileURLs: files, source: "finder-sync", confidence: 0.99))
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let shortcutObserver { NotificationCenter.default.removeObserver(shortcutObserver) }
        hotKeyManager.unregister()
    }
}
