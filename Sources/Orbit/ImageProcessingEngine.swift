import AppKit
import CoreImage
import ImageIO
import PDFKit
import UniformTypeIdentifiers

enum ImageProcessingError: LocalizedError {
    case unreadableImage
    case unsupportedOutputType
    case couldNotCreateDestination
    case invalidOutput

    var errorDescription: String? {
        switch self {
        case .unreadableImage: "Orbit could not read this image."
        case .unsupportedOutputType: "The requested image format is not supported."
        case .couldNotCreateDestination: "Orbit could not create the output file."
        case .invalidOutput: "The output file did not pass validation."
        }
    }
}

enum ImageProcessingEngine {
    static func convertImage(_ source: URL, outputTypeIdentifier: String, outputDirectory: URL, suffix: String = "converted", quality: Double = 0.92) throws -> URL {
        guard let type = UTType(outputTypeIdentifier), [UTType.jpeg.identifier, UTType.png.identifier].contains(type.identifier) else {
            throw ImageProcessingError.unsupportedOutputType
        }
        guard let image = readImage(source) else { throw ImageProcessingError.unreadableImage }
        let fileExtension = type.preferredFilenameExtension ?? "img"
        return try encode(image, source: source, outputDirectory: outputDirectory, suffix: suffix,
                          fileExtension: fileExtension, typeIdentifier: type.identifier,
                          properties: type.conforms(to: .jpeg) ? [kCGImageDestinationLossyCompressionQuality: quality] : [:])
    }

    static func compressJPEG(_ source: URL, outputDirectory: URL, quality: Double = 0.72) throws -> URL {
        try convertImage(source, outputTypeIdentifier: UTType.jpeg.identifier, outputDirectory: outputDirectory,
                         suffix: "compressed", quality: quality)
    }

    static func resizeToHalf(_ source: URL, outputDirectory: URL) throws -> URL {
        guard let image = readImage(source) else { throw ImageProcessingError.unreadableImage }
        let width = max(1, image.width / 2), height = max(1, image.height / 2)
        let transformed = CIImage(cgImage: image).transformed(by: CGAffineTransform(scaleX: CGFloat(width) / CGFloat(image.width), y: CGFloat(height) / CGFloat(image.height)))
        let rectangle = CGRect(x: 0, y: 0, width: width, height: height)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let coreImageResult = CIContext(options: [.cacheIntermediates: false]).createCGImage(transformed, from: rectangle, format: .RGBA8, colorSpace: colorSpace)
        let resized = coreImageResult ?? resizeWithBitmapContext(image, width: width, height: height, colorSpace: colorSpace)
        guard let resized else {
            throw ImageProcessingError.invalidOutput
        }
        let outputType = ["jpg", "jpeg"].contains(source.pathExtension.lowercased()) ? UTType.jpeg : UTType.png
        return try encode(resized, source: source, outputDirectory: outputDirectory, suffix: "half-size",
                          fileExtension: outputType.preferredFilenameExtension ?? "png", typeIdentifier: outputType.identifier,
                          properties: outputType.identifier == UTType.jpeg.identifier ? [kCGImageDestinationLossyCompressionQuality: 0.92] : [:])
    }

    static func imageToPDF(_ source: URL, outputDirectory: URL) throws -> URL {
        guard let cgImage = readImage(source) else { throw ImageProcessingError.unreadableImage }
        let output = try uniqueOutput(source: source, directory: outputDirectory, suffix: "", extension: "pdf")
        var mediaBox = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { throw ImageProcessingError.couldNotCreateDestination }
        pdfContext.beginPDFPage(nil)
        pdfContext.draw(cgImage, in: mediaBox)
        pdfContext.endPDFPage()
        pdfContext.closePDF()
        guard let validation = PDFDocument(url: output), validation.pageCount == 1 else {
            try? FileManager.default.removeItem(at: output)
            throw ImageProcessingError.invalidOutput
        }
        return output
    }

    static func imageDimensions(_ source: URL) -> CGSize? {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGSize(width: width, height: height)
    }

    static func writePNG(_ image: CGImage, source: URL, outputDirectory: URL, suffix: String) throws -> URL {
        try encode(image, source: source, outputDirectory: outputDirectory, suffix: suffix,
                   fileExtension: "png", typeIdentifier: UTType.png.identifier, properties: [:])
    }

    private static func readImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func resizeWithBitmapContext(_ image: CGImage, width: Int, height: Int, colorSpace: CGColorSpace) -> CGImage? {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private static func encode(_ image: CGImage, source: URL, outputDirectory: URL, suffix: String,
                               fileExtension: String, typeIdentifier: String, properties: [CFString: Any]) throws -> URL {
        let output = try uniqueOutput(source: source, directory: outputDirectory, suffix: suffix, extension: fileExtension)
        var outputImage = image
        if typeIdentifier == UTType.jpeg.identifier, image.alphaInfo != .none, image.alphaInfo != .noneSkipFirst, image.alphaInfo != .noneSkipLast {
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            if let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                                       bytesPerRow: image.width * 4, space: colorSpace,
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) {
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                outputImage = context.makeImage() ?? image
            }
        }
        guard let destination = CGImageDestinationCreateWithURL(output as CFURL, typeIdentifier as CFString, 1, nil) else {
            throw ImageProcessingError.couldNotCreateDestination
        }
        CGImageDestinationAddImage(destination, outputImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination),
              let check = CGImageSourceCreateWithURL(output as CFURL, nil),
              CGImageSourceGetCount(check) == 1,
              CGImageSourceCreateImageAtIndex(check, 0, nil) != nil else {
            try? FileManager.default.removeItem(at: output)
            throw ImageProcessingError.invalidOutput
        }
        return output
    }

    private static func uniqueOutput(source: URL, directory: URL, suffix: String, extension fileExtension: String) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let baseName = source.deletingPathExtension().lastPathComponent + (suffix.isEmpty ? "" : "-\(suffix)")
        var candidate = directory.appendingPathComponent(baseName).appendingPathExtension(fileExtension)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName)-\(index)").appendingPathExtension(fileExtension)
            index += 1
        }
        return candidate
    }
}
