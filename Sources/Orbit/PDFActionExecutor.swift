import AppKit

enum PDFActionExecutor {
    private static var outputDirectory: URL {
        let saved = UserDefaults.standard.string(forKey: "orbit.outputDirectory")
        return URL(fileURLWithPath: saved ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.path, isDirectory: true)
    }

    @MainActor static func convertToImages(_ source: URL?) async -> String {
        guard let source else { return "Select a PDF first." }
        do {
            let outputDirectory = outputDirectory
            let files = try await Task.detached(priority: .userInitiated) {
                try PDFProcessingEngine.renderPagesAsPNG(source, outputDirectory: outputDirectory)
            }.value
            if !files.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(files); return "Saved \(files.count) PNG page\(files.count == 1 ? "" : "s")" }
            return "No pages were rendered."
        } catch { return "Could not convert PDF: \(error.localizedDescription)" }
    }
}
