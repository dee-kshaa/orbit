import Foundation

enum OrbitContextKind: String, CaseIterable, Codable {
    case image, pdf, document, text, file, folder, url, multipleFiles, clipboard, unknown
}

struct OrbitContext: Sendable {
    var kind: OrbitContextKind = .unknown
    var fileURLs: [URL] = []
    var text: String?
    var detail: String = "Choose a file, select text, or use the clipboard to get started."
    var source: String = "none"
    var confidence: Double = 0
    var metadata: [String: String] = [:]
    var supportedActionIDs: [String] = []
}

struct OrbitAction: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let description: String
    let supportedContexts: Set<OrbitContextKind>
    let handler: @MainActor (OrbitContext) async -> String
}

@MainActor
final class ActionRegistry {
    static let shared = ActionRegistry()
    private(set) var actions: [OrbitAction] = []

    private init() {
        actions = [
            OrbitAction(id: "image-info", name: "File Info", symbol: "info.circle", description: "Inspect file type, dimensions, and size", supportedContexts: [.image, .pdf, .document, .file, .folder, .multipleFiles]) { context in
                await ImageActionExecutor.inspectSelection(context.fileURLs)
            },
            OrbitAction(id: "image-to-pdf", name: "Image to PDF", symbol: "doc.richtext", description: "Create a PDF from an image", supportedContexts: [.image]) { context in
                await ImageActionExecutor.convertToPDF(context.fileURLs.first)
            },
            OrbitAction(id: "compress-image", name: "Compress Image", symbol: "arrow.down.right.and.arrow.up.left", description: "Save an optimized JPEG copy", supportedContexts: [.image]) { context in
                await ImageActionExecutor.compress(context.fileURLs.first)
            },
            OrbitAction(id: "resize-image", name: "Resize Image", symbol: "arrow.up.left.and.arrow.down.right", description: "Create a smaller image copy", supportedContexts: [.image]) { context in
                await ImageActionExecutor.resize(context.fileURLs.first)
            },
            OrbitAction(id: "convert-image", name: "Convert Image", symbol: "arrow.left.arrow.right", description: "Convert to PNG or JPEG", supportedContexts: [.image]) { context in
                await ImageActionExecutor.convert(context.fileURLs.first)
            },
            OrbitAction(id: "text-stats", name: "Text Stats", symbol: "text.alignleft", description: "Count words, characters, and lines locally", supportedContexts: [.text]) { context in
                TextActionExecutor.statistics(context.text ?? "")
            },
            OrbitAction(id: "copy-text", name: "Copy Text", symbol: "doc.on.doc", description: "Copy selected text to the clipboard", supportedContexts: [.text]) { context in
                TextActionExecutor.copy(context.text ?? "")
            },
            OrbitAction(id: "copy-clean-url", name: "Copy Clean URL", symbol: "link", description: "Copy URL without common tracking parameters", supportedContexts: [.url]) { context in
                URLActionExecutor.copyClean(context.text ?? "")
            },
            OrbitAction(id: "save-url", name: "Save URL", symbol: "bookmark", description: "Save a macOS Internet Location file", supportedContexts: [.url]) { context in
                URLActionExecutor.save(context.text ?? "")
            },
            OrbitAction(id: "pdf-to-png", name: "PDF to PNG", symbol: "photo", description: "Render every PDF page to a PNG image", supportedContexts: [.pdf]) { context in
                await PDFActionExecutor.convertToImages(context.fileURLs.first)
            },
            OrbitAction(id: "duplicate", name: "Duplicate", symbol: "plus.square.on.square", description: "Create a separate copy in the output folder", supportedContexts: [.image, .pdf, .document, .file, .folder]) { context in
                await FileActionExecutor.duplicate(context.fileURLs.first)
            },
            OrbitAction(id: "zip", name: "Create ZIP", symbol: "archivebox", description: "Create and validate a ZIP copy", supportedContexts: [.image, .pdf, .document, .file, .folder]) { context in
                await FileActionExecutor.zip(context.fileURLs.first)
            },
            OrbitAction(id: "folder-size", name: "Folder Size", symbol: "folder.badge.questionmark", description: "Calculate the total size of files in this folder", supportedContexts: [.folder]) { context in
                await FileActionExecutor.folderSize(context.fileURLs.first)
            },
            OrbitAction(id: "choose-file", name: "Choose File", symbol: "doc.badge.plus", description: "Choose a file for Orbit actions", supportedContexts: Set(OrbitContextKind.allCases)) { _ in
                await ImageActionExecutor.chooseAndInspect()
            }
        ]
    }

    func available(for context: OrbitContext) -> [OrbitAction] {
        actions.filter { $0.supportedContexts.contains(context.kind) }
    }
}
