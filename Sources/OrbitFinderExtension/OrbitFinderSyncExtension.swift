import AppKit
import FinderSync

final class OrbitFinderSyncExtension: FIFinderSync {
    override init() {
        super.init()
        FIFinderSyncController.default().directoryURLs = [FileManager.default.homeDirectoryForCurrentUser]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems,
              let urls = FIFinderSyncController.default().selectedItemURLs(),
              !urls.isEmpty else { return nil }
        let menu = NSMenu(title: "Orbit")
        let title = urls.count == 1 ? "Open with Orbit" : "Open \(urls.count) Items with Orbit"
        let item = menu.addItem(withTitle: title, action: #selector(openInOrbit(_:)), keyEquivalent: "")
        item.target = self
        return menu
    }

    @objc private func openInOrbit(_ sender: Any?) {
        guard let urls = FIFinderSyncController.default().selectedItemURLs(),
              !urls.isEmpty, urls.count <= 50 else { return }
        do {
            let bookmarks = try urls.filter(\.isFileURL).map { try $0.bookmarkData(options: []) }
            guard !bookmarks.isEmpty else { return }
            var components = URLComponents()
            components.scheme = "orbit"
            components.host = "finder"
            components.queryItems = bookmarks.map { URLQueryItem(name: "bookmark", value: $0.base64EncodedString()) }
            guard let launchURL = components.url else { return }
            NSWorkspace.shared.open(launchURL)
        } catch {
            NSLog("Orbit Finder handoff failed: %@", error.localizedDescription)
        }
    }
}
