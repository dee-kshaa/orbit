import AppKit
import ApplicationServices
import UniformTypeIdentifiers

@MainActor
struct ContextDetectionEngine {
    func detect() -> OrbitContext {
        let accessibility = AccessibilityContextProvider().detect()
        if accessibility.kind != .unknown { return enriching(accessibility) }

        if UserDefaults.standard.bool(forKey: "orbit.clipboardFallbackEnabled") {
            let clipboard = ClipboardContextProvider().detect()
            if clipboard.kind != .unknown { return enriching(clipboard) }
        }

        return enriching(accessibility)
    }

    private func enriching(_ context: OrbitContext) -> OrbitContext {
        var result = context
        result.supportedActionIDs = ActionRegistry.shared.available(for: context).map(\.id)
        return result
    }

    func context(forFileURLs urls: [URL], source: String, confidence: Double) -> OrbitContext {
        guard !urls.isEmpty else { return enriching(OrbitContext(detail: "No file selection was provided.", source: source)) }
        if urls.count > 1 {
            let totalBytes = urls.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            return enriching(OrbitContext(kind: .multipleFiles, fileURLs: urls, detail: "\(urls.count) selected items", source: source, confidence: confidence,
                                           metadata: ["itemCount": "\(urls.count)", "totalSizeBytes": "\(totalBytes)"]))
        }
        return enriching(AccessibilityContextProvider().classifyFile(urls[0], source: source, confidence: confidence))
    }
}

@MainActor
struct AccessibilityContextProvider {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    func detect() -> OrbitContext {
        guard Self.isTrusted else {
            return OrbitContext(detail: "Accessibility access is off. Enable it in System Settings to detect selections.", source: "accessibility", confidence: 0)
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return OrbitContext() }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)

        if let focused = axElement(attribute(axApp, "AXFocusedUIElement")),
           let selectedText = attribute(focused, "AXSelectedText") as? String,
           !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return classifyText(selectedText, source: "accessibility", confidence: 0.92)
        }

        let focusedWindow = axElement(attribute(axApp, "AXFocusedWindow"))
        let windowURL = urlValue(attribute(focusedWindow, "AXDocument"))
        var selected = selectedElements(from: focusedWindow).compactMap { elementURL($0, base: app.bundleIdentifier == "com.apple.finder" ? windowURL : nil) }

        if selected.isEmpty, let focused = axElement(attribute(axApp, "AXFocusedUIElement")),
           let url = elementURL(focused, base: app.bundleIdentifier == "com.apple.finder" ? windowURL : nil) {
            selected = [url]
        }
        selected = Array(NSOrderedSet(array: selected)) as? [URL] ?? selected
        guard !selected.isEmpty else {
            return OrbitContext(detail: "No selection was exposed by the frontmost app. You can choose a file or enable clipboard fallback.", source: "accessibility", confidence: 0.1)
        }
        if selected.count > 1 {
            let totalBytes = selected.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
            return OrbitContext(kind: .multipleFiles, fileURLs: selected, detail: "\(selected.count) selected items", source: app.bundleIdentifier ?? "accessibility", confidence: app.bundleIdentifier == "com.apple.finder" ? 0.82 : 0.62,
                                metadata: ["itemCount": "\(selected.count)", "totalSizeBytes": "\(totalBytes)"])
        }
        return classifyFile(selected[0], source: app.bundleIdentifier ?? "accessibility", confidence: app.bundleIdentifier == "com.apple.finder" ? 0.88 : 0.7)
    }

    private func selectedElements(from window: AXUIElement?) -> [AXUIElement] {
        guard let window else { return [] }
        var values: [AXUIElement] = []
        for key in ["AXSelectedChildren", "AXSelectedRows", "AXSelectedCells"] {
            if let children = attribute(window, key) as? [AXUIElement], !children.isEmpty { values.append(contentsOf: children) }
        }
        return values
    }

    private func elementURL(_ element: AXUIElement, base: URL?) -> URL? {
        for key in ["AXURL", "AXDocument"] {
            if let url = urlValue(attribute(element, key)), FileManager.default.fileExists(atPath: url.path) { return url }
        }
        for key in ["AXValue", "AXTitle", "AXFilename"] {
            guard let value = attribute(element, key) as? String, !value.isEmpty else { continue }
            if value.hasPrefix("file://"), let url = URL(string: value), FileManager.default.fileExists(atPath: url.path) { return url }
            let candidate: URL? = value.hasPrefix("/") ? URL(fileURLWithPath: value) : base?.appendingPathComponent(value)
            if let candidate, FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private func attribute(_ element: AXUIElement?, _ name: String) -> AnyObject? {
        guard let element else { return nil }
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return result == .success ? value : nil
    }

    private func axElement(_ value: AnyObject?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private func urlValue(_ value: AnyObject?) -> URL? {
        if let url = value as? URL { return url }
        if let string = value as? String {
            if let url = URL(string: string), url.isFileURL { return url }
            if string.hasPrefix("/") { return URL(fileURLWithPath: string) }
        }
        return nil
    }

    private func classifyText(_ text: String, source: String, confidence: Double) -> OrbitContext {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil {
            return OrbitContext(kind: .url, text: trimmed, detail: url.host ?? trimmed, source: source, confidence: confidence)
        }
        let words = text.split(whereSeparator: \.isWhitespace).count
        return OrbitContext(kind: .text, text: text, detail: "Selected text · \(text.count) characters", source: source, confidence: confidence,
                            metadata: ["characterCount": "\(text.count)", "wordCount": "\(words)", "lineCount": "\(text.components(separatedBy: .newlines).count)"])
    }

    func classifyFile(_ url: URL, source: String, confidence: Double) -> OrbitContext {
        var isDirectory: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        if isDirectory.boolValue { return OrbitContext(kind: .folder, fileURLs: [url], detail: url.lastPathComponent, source: source, confidence: confidence) }
        let kind: OrbitContextKind = if SupportedContentTypes.isImage(url) { .image }
        else if SupportedContentTypes.isPDF(url) { .pdf }
        else if SupportedContentTypes.isText(url) || SupportedContentTypes.isDocument(url) { .document }
        else { .file }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        // Keep selection detection nonblocking. Opening an iCloud/File Provider image
        // with ImageIO can wait for a download, so dimensions belong to the explicit
        // image-info action rather than the main-thread context pass.
        let metadata = ["filename": url.lastPathComponent, "extension": url.pathExtension.lowercased(), "sizeBytes": "\(size)"]
        return OrbitContext(kind: kind, fileURLs: [url], detail: url.lastPathComponent, source: source, confidence: confidence, metadata: metadata)
    }
}

@MainActor
struct ClipboardContextProvider {
    func detect() -> OrbitContext {
        let pasteboard = NSPasteboard.general
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return ContextDetectionEngine().context(forFileURLs: urls, source: "clipboard", confidence: urls.count == 1 ? 0.78 : 0.74)
        }
        if let string = pasteboard.string(forType: .string), !string.isEmpty {
            if let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
               ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil {
                return OrbitContext(kind: .url, text: string, detail: url.host ?? string, source: "clipboard", confidence: 0.72)
            }
            return OrbitContext(kind: .text, text: string, detail: "Clipboard text · \(string.count) characters", source: "clipboard", confidence: 0.72)
        }
        return OrbitContext(detail: "Clipboard fallback is enabled, but there is no readable text or file URL.", source: "clipboard", confidence: 0.1)
    }
}
