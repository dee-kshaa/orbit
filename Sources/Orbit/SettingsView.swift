import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage("orbit.appearance") private var appearance = "system"
    @AppStorage("orbit.outputDirectory") private var outputDirectory = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path ?? ""
    @AppStorage("orbit.compressionQuality") private var compressionQuality = 0.72
    @State private var shortcutText = ShortcutPreferences.current.label
    @State private var shortcutMessage: String?
    @State private var recordingShortcut = false
    @State private var accessibilityTrusted = AccessibilityContextProvider.isTrusted
    @State private var launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
    @State private var launchItemMessage: String?

    var body: some View {
        Form {
            Section("Activation") {
                HStack {
                    Text("Global shortcut")
                    Spacer()
                    Text(shortcutText).font(.system(.body, design: .monospaced))
                    Button(recordingShortcut ? "Press a shortcut…" : "Change") { recordingShortcut = true }
                    Button("Reset") { setDefaultShortcut() }
                }
                if recordingShortcut {
                    ShortcutRecorderView(isRecording: $recordingShortcut) { shortcut in
                        ShortcutPreferences.save(shortcut)
                        shortcutText = shortcut.label
                        shortcutMessage = ""
                    }
                    .frame(height: 30)
                }
                if ShortcutPreferences.lastRegistrationFailed {
                    Label("Shortcut registration failed. Choose another shortcut or close the conflicting app.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
                if let shortcutMessage { Text(shortcutMessage).font(.caption).foregroundStyle(.secondary) }
            }
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }
                .onChange(of: appearance) { _, value in
                    NSApp.appearance = value == "system" ? nil : NSAppearance(named: value == "dark" ? .darkAqua : .aqua)
                }
            }
            Section("Output") {
                HStack {
                    Text(outputDirectory).lineLimit(1).truncationMode(.middle).font(.caption)
                    Spacer()
                    Button("Choose…") { chooseOutputDirectory() }
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack { Text("JPEG quality"); Spacer(); Text("\(Int(compressionQuality * 100))%") }
                    Slider(value: $compressionQuality, in: 0.4...0.95, step: 0.05)
                    Text("Compression exports a new JPEG copy. Lower quality usually reduces size; the result size is checked after saving.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLoginEnabled)
                    .onChange(of: launchAtLoginEnabled) { _, enabled in updateLaunchAtLogin(enabled) }
                Text(launchItemMessage ?? loginItemStatusText)
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Context detection") {
                HStack {
                    Label(accessibilityTrusted ? "Accessibility access enabled" : "Accessibility access not enabled",
                          systemImage: accessibilityTrusted ? "checkmark.circle.fill" : "lock.circle")
                    Spacer()
                    Button("Request Access") {
                        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { accessibilityTrusted = AccessibilityContextProvider.isTrusted }
                    }
                }
                Text("Needed to read selected text or Finder selection where an app exposes it. System Settings → Privacy & Security → Accessibility.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Use clipboard when no selection is available", isOn: .init(
                    get: { UserDefaults.standard.bool(forKey: "orbit.clipboardFallbackEnabled") },
                    set: { UserDefaults.standard.set($0, forKey: "orbit.clipboardFallbackEnabled") }
                ))
                Text("Context source and confidence are shown in the radial palette. Apps may not expose their selection through Accessibility.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .frame(minWidth: 460, minHeight: 380)
        .onAppear {
            accessibilityTrusted = AccessibilityContextProvider.isTrusted
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
        }
    }

    private func setDefaultShortcut() {
        let shortcut = KeyboardShortcut()
        ShortcutPreferences.save(shortcut)
        shortcutText = shortcut.label
        shortcutMessage = ""
        ShortcutPreferences.lastRegistrationFailed = false
    }

    private func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { outputDirectory = url.path }
    }

    private var loginItemStatusText: String {
        switch SMAppService.mainApp.status {
        case .enabled: "Orbit will open when you sign in."
        case .requiresApproval: "Approve Orbit under System Settings → General → Login Items."
        case .notRegistered: "Orbit will stay out of Login Items until enabled here."
        case .notFound: "Place Orbit.app in Applications to enable launch at login."
        @unknown default: "Login item status is unavailable."
        }
    }

    @MainActor private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            launchItemMessage = nil
        } catch {
            launchAtLoginEnabled = SMAppService.mainApp.status == .enabled
            launchItemMessage = error.localizedDescription
        }
    }
}

private struct ShortcutRecorderView: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onRecorded: (KeyboardShortcut) -> Void

    func makeNSView(context: Context) -> ShortcutCaptureNSView {
        let view = ShortcutCaptureNSView()
        view.onRecorded = { shortcut in
            onRecorded(shortcut)
            isRecording = false
        }
        view.isRecording = isRecording
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureNSView, context: Context) {
        nsView.onRecorded = { shortcut in
            onRecorded(shortcut)
            isRecording = false
        }
        nsView.isRecording = isRecording
        if isRecording { DispatchQueue.main.async { nsView.window?.makeFirstResponder(nsView) } }
    }
}

private final class ShortcutCaptureNSView: NSView {
    var onRecorded: ((KeyboardShortcut) -> Void)?
    var isRecording = false
    override var acceptsFirstResponder: Bool { isRecording }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlBackgroundColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        let text = isRecording ? "Press keys together · Esc cancels" : "Shortcut recorder"
        (text as NSString).draw(at: NSPoint(x: 9, y: 7), withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { return }
        if event.keyCode == 53 { isRecording = false; needsDisplay = true; window?.makeFirstResponder(nil); return }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard !flags.isEmpty else { NSSound.beep(); return }
        var carbon: UInt32 = 0
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        let keyCode = UInt32(event.keyCode)
        let modifiers = [flags.contains(.control) ? "⌃" : "", flags.contains(.option) ? "⌥" : "", flags.contains(.shift) ? "⇧" : "", flags.contains(.command) ? "⌘" : ""].joined()
        let keyName = Self.keyNames[keyCode] ?? "Key \(keyCode)"
        onRecorded?(KeyboardShortcut(keyCode: keyCode, carbonModifiers: carbon, label: "\(modifiers) \(keyName)"))
        isRecording = false
        needsDisplay = true
        window?.makeFirstResponder(nil)
    }

    private static let keyNames: [UInt32: String] = [
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "Return", UInt32(kVK_Tab): "Tab",
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C", UInt32(kVK_ANSI_D): "D",
        UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F", UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H",
        UInt32(kVK_ANSI_I): "I", UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O", UInt32(kVK_ANSI_P): "P",
        UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R", UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T",
        UInt32(kVK_ANSI_U): "U", UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z"
    ]
}
