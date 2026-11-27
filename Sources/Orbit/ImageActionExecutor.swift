import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ImageActionExecutor {
    private static var outputDirectory: URL {
        let saved = UserDefaults.standard.string(forKey: "orbit.outputDirectory")
        return URL(fileURLWithPath: saved ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.path, isDirectory: true)
    }

    @MainActor static func chooseFileURL() async -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .pdf, .item]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    @MainActor static func chooseAndInspect() async -> String {
        guard let url = await chooseFileURL() else { return "No file selected." }
        return await inspect(url)
    }

    @MainActor static func inspect(_ url: URL?) async -> String {
        guard let url else { return "No file is selected. Use Choose File to select one." }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey, .isDirectoryKey])
            let size = ByteCountFormatter.string(fromByteCount: Int64(values.fileSize ?? 0), countStyle: .file)
            var detail = "\(url.lastPathComponent)\n\(values.contentType?.localizedDescription ?? "File") · \(size)"
            if let dimensions = ImageProcessingEngine.imageDimensions(url) {
                detail += "\n\(Int(dimensions.width)) × \(Int(dimensions.height)) px"
            }
            return detail
        } catch { return "Could not inspect file: \(error.localizedDescription)" }
    }

    @MainActor static func inspectSelection(_ urls: [URL]) async -> String {
        guard !urls.isEmpty else { return "No file is selected. Use Choose File to select one." }
        if urls.count == 1 { return await inspect(urls[0]) }
        var total: Int64 = 0
        for url in urls { total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        let names = urls.prefix(3).map(\.lastPathComponent).joined(separator: "\n")
        let remainder = urls.count > 3 ? "\n+ \(urls.count - 3) more" : ""
        return "\(urls.count) selected items\n\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) total\n\(names)\(remainder)"
    }

    @MainActor static func convertToPDF(_ source: URL?) async -> String {
        guard let source else { return "Select an image first." }
        do {
            let outputDirectory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) {
                try ImageProcessingEngine.imageToPDF(source, outputDirectory: outputDirectory)
            }.value
            reveal(output)
            return "Saved \(output.lastPathComponent)"
        } catch { return "Could not create PDF: \(error.localizedDescription)" }
    }

    @MainActor static func compress(_ source: URL?) async -> String {
        guard let source else { return "Select an image first." }
        do {
            let outputDirectory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) {
                try ImageProcessingEngine.compressJPEG(source, outputDirectory: outputDirectory,
                                                        quality: UserDefaults.standard.double(forKey: "orbit.compressionQuality") == 0 ? 0.72 : UserDefaults.standard.double(forKey: "orbit.compressionQuality"))
            }.value
            reveal(output)
            let inputBytes = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let outputBytes = (try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let comparison = outputBytes < inputBytes ? "smaller" : "not smaller"
            return "Saved JPEG copy (\(ByteCountFormatter.string(fromByteCount: Int64(inputBytes), countStyle: .file)) → \(ByteCountFormatter.string(fromByteCount: Int64(outputBytes), countStyle: .file)); \(comparison))"
        } catch { return "Could not compress image: \(error.localizedDescription)" }
    }

    @MainActor static func resize(_ source: URL?) async -> String {
        guard let source else { return "Select an image first." }
        do {
            let outputDirectory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) {
                try ImageProcessingEngine.resizeToHalf(source, outputDirectory: outputDirectory)
            }.value
            reveal(output)
            return "Saved half-size copy \(output.lastPathComponent)"
        } catch { return "Could not resize image: \(error.localizedDescription)" }
    }

    @MainActor static func convert(_ source: URL?) async -> String {
        guard let source else { return "Select an image first." }
        let alert = NSAlert(); alert.messageText = "Convert image"; alert.informativeText = "Choose the format for the new copy."
        alert.addButton(withTitle: "PNG"); alert.addButton(withTitle: "JPEG"); alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        guard response != .alertThirdButtonReturn else { return "Conversion cancelled." }
        let type = response == .alertFirstButtonReturn ? UTType.png.identifier : UTType.jpeg.identifier
        do {
            let outputDirectory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) {
                try ImageProcessingEngine.convertImage(source, outputTypeIdentifier: type, outputDirectory: outputDirectory)
            }.value
            reveal(output)
            return "Saved \(output.lastPathComponent)"
        } catch { return "Could not convert image: \(error.localizedDescription)" }
    }

    @MainActor private static func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
