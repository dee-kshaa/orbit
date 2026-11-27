import Foundation

enum SupportedContentTypes {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "tif", "tiff", "heic", "heif", "gif", "bmp", "webp"]
    static let textExtensions: Set<String> = ["txt", "md", "rtf", "rtfd", "csv", "json", "xml", "html", "htm", "swift", "c", "h", "py", "js", "css"]
    static let documentExtensions: Set<String> = ["doc", "docx", "odt", "pages", "xls", "xlsx", "ods", "numbers", "ppt", "pptx", "odp", "key", "epub"]

    static func isImage(_ url: URL) -> Bool { imageExtensions.contains(url.pathExtension.lowercased()) }
    static func isPDF(_ url: URL) -> Bool { url.pathExtension.lowercased() == "pdf" }
    static func isText(_ url: URL) -> Bool { textExtensions.contains(url.pathExtension.lowercased()) }
    static func isDocument(_ url: URL) -> Bool { documentExtensions.contains(url.pathExtension.lowercased()) }
}
