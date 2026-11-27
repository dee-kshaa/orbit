import AppKit
import Foundation

enum TextActionExecutor {
    @MainActor static func statistics(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).count
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
        return "\(words) words · \(text.count) characters · \(lines) lines"
    }

    @MainActor static func copy(_ text: String) -> String {
        guard !text.isEmpty else { return "There is no selected text." }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        return "Copied \(text.count) characters."
    }
}

enum URLActionExecutor {
    @MainActor static func copyClean(_ source: String) -> String {
        guard let cleaned = cleanedURL(source) else { return "The selected text is not a valid web URL." }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(cleaned.absoluteString, forType: .string)
        return "Copied \(cleaned.host ?? cleaned.absoluteString) without common tracking parameters."
    }

    @MainActor static func save(_ source: String) -> String {
        guard let url = cleanedURL(source) else { return "The selected text is not a valid web URL." }
        let name = (url.host ?? "web-link").replacingOccurrences(of: ":", with: "-") + ".webloc"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [.internetLocation]
        guard panel.runModal() == .OK, let destination = panel.url else { return "Save cancelled." }
        let plist: [String: String] = ["URL": url.absoluteString]
        do {
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: destination, options: .atomic)
            NSWorkspace.shared.activateFileViewerSelecting([destination])
            return "Saved \(destination.lastPathComponent)"
        } catch { return "Could not save URL: \(error.localizedDescription)" }
    }

    static func cleanedURL(_ source: String) -> URL? {
        guard var components = URLComponents(string: source.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""), components.host != nil else { return nil }
        let trackingNames: Set<String> = ["fbclid", "gclid", "dclid", "msclkid", "mc_cid", "mc_eid", "igshid", "ref"]
        components.queryItems = components.queryItems?.filter { item in
            let key = item.name.lowercased()
            return !key.hasPrefix("utm_") && !trackingNames.contains(key)
        }
        if components.queryItems?.isEmpty == true { components.queryItems = nil }
        return components.url
    }
}
