import AppKit
import os
import SwiftUI

final class OrbitPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

struct OutsideClickDismissalGate {
    private(set) var suppressionDepth = 0
    private(set) var generation: UInt64 = 0

    mutating func makeToken() -> UInt64 {
        generation &+= 1
        return generation
    }

    mutating func suspend() {
        suppressionDepth += 1
        generation &+= 1
    }

    mutating func resume() {
        suppressionDepth = max(0, suppressionDepth - 1)
        generation &+= 1
    }

    mutating func invalidate() {
        generation &+= 1
    }

    func shouldDismiss(for token: UInt64) -> Bool {
        suppressionDepth == 0 && token == generation
    }
}

@MainActor
final class RadialMenuController: NSObject, NSWindowDelegate {
    static let shared = RadialMenuController()
    private let logger = Logger(subsystem: "com.orbit.launcher", category: "palette")
    private let size = CGSize(width: 360, height: 360)
    private var panel: OrbitPanel!
    private var isVisible = false
    private var outsideMonitor: Any?
    private var outsideDismissalGate = OutsideClickDismissalGate()

    func prepare() {
        guard panel == nil else { return }
        panel = OrbitPanel(contentRect: NSRect(origin: .zero, size: size),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hasShadow = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: RadialMenuView(context: OrbitContext(), onDismiss: { [weak self] in self?.dismiss() }))
    }

    func toggle() { isVisible ? dismiss() : present() }

    func present(contextOverride: OrbitContext? = nil) {
        logger.info("Palette presentation requested")
        prepare()
        let context = contextOverride ?? ContextDetectionEngine().detect()
        panel.contentView = NSHostingView(rootView: RadialMenuView(context: context, onDismiss: { [weak self] in self?.dismiss() }))
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else {
            logger.error("Palette presentation stopped because no display is available")
            return
        }
        let cursor = NSEvent.mouseLocation
        let visible = screen.visibleFrame
        let x = min(max(cursor.x - size.width / 2, visible.minX), visible.maxX - size.width)
        let y = min(max(cursor.y - size.height / 2, visible.minY), visible.maxY - size.height)
        panel.setFrameOrigin(NSPoint(x: x, y: y))
        panel.alphaValue = 0
        // Accessory apps are inactive after Launch Services starts them. Activate Orbit
        // before making the nonactivating panel key so it can receive Escape/navigation.
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        isVisible = true
        logger.info("Palette ordered front at x=\(x), y=\(y)")
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            panel.animator().alphaValue = 1
        }
        installOutsideClickMonitor()
    }

    func suspendOutsideClickDismissal() {
        outsideDismissalGate.suspend()
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
    }

    func resumeOutsideClickDismissal() {
        outsideDismissalGate.resume()
        guard outsideDismissalGate.suppressionDepth == 0, isVisible else { return }
        installOutsideClickMonitor()
    }

    private func installOutsideClickMonitor() {
        guard outsideMonitor == nil, outsideDismissalGate.suppressionDepth == 0 else { return }
        let token = outsideDismissalGate.makeToken()
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.outsideDismissalGate.shouldDismiss(for: token) else { return }
                self.logger.info("Palette dismissed by outside click")
                self.dismiss()
            }
        }
    }

    func dismiss() {
        guard isVisible else { return }
        logger.info("Palette dismissed")
        isVisible = false
        outsideDismissalGate.invalidate()
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel.orderOut(nil)
                self?.panel.alphaValue = 1
            }
        })
    }

    func windowDidResignKey(_ notification: Notification) {
        // Losing key status is normal while an accessory app transitions to active.
        // Dismissal is handled by Escape, explicit actions, or the outside-click monitor.
        if isVisible { logger.info("Palette window resigned key; keeping it visible") }
    }
}
