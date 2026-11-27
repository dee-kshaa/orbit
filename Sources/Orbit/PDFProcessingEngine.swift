import CoreGraphics
import Foundation
import ImageIO
import PDFKit

enum PDFProcessingError: LocalizedError {
    case unreadablePDF
    case invalidPage(Int)
    var errorDescription: String? {
        switch self {
        case .unreadablePDF: "Orbit could not read this PDF."
        case .invalidPage(let page): "Could not render PDF page \(page)."
        }
    }
}

enum PDFProcessingEngine {
    static func renderPagesAsPNG(_ source: URL, outputDirectory: URL, scale: CGFloat = 1.5) throws -> [URL] {
        guard let document = CGPDFDocument(source as CFURL), document.numberOfPages > 0 else { throw PDFProcessingError.unreadablePDF }
        var output: [URL] = []
        for index in 1...document.numberOfPages {
            guard let page = document.page(at: index) else { throw PDFProcessingError.invalidPage(index) }
            let box = page.getBoxRect(.mediaBox).standardized
            guard box.width.isFinite, box.height.isFinite, box.width > 0, box.height > 0 else { throw PDFProcessingError.invalidPage(index) }
            let effectiveScale = min(max(scale, 0.25), 4000 / max(box.width, box.height))
            let width = max(1, Int(box.width * effectiveScale)), height = max(1, Int(box.height * effectiveScale))
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
                throw PDFProcessingError.invalidPage(index)
            }
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.saveGState()
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: effectiveScale, y: -effectiveScale)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.drawPDFPage(page)
            context.restoreGState()
            guard let image = context.makeImage() else { throw PDFProcessingError.invalidPage(index) }
            output.append(try ImageProcessingEngine.writePNG(image, source: source, outputDirectory: outputDirectory, suffix: "page-\(index)"))
        }
        return output
    }
}
