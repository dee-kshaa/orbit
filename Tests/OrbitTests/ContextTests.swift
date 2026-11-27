import XCTest
import CoreGraphics
import ImageIO
import PDFKit
import UniformTypeIdentifiers
@testable import Orbit

final class ContextTests: XCTestCase {
    func testOutsideClickDismissalIgnoresFilePickerClicksAndStaleEvents() {
        var gate = OutsideClickDismissalGate()
        let pickerOpenToken = gate.makeToken()

        gate.suspend()
        XCTAssertFalse(gate.shouldDismiss(for: pickerOpenToken))

        gate.resume()
        XCTAssertFalse(gate.shouldDismiss(for: pickerOpenToken), "Events queued before the picker closes must stay invalid")

        let resumedToken = gate.makeToken()
        XCTAssertTrue(gate.shouldDismiss(for: resumedToken), "Outside clicks should dismiss the palette again after selection")
    }

    func testUnknownContextIncludesSafeFallback() {
        let context = OrbitContext()
        XCTAssertEqual(context.kind, .unknown)
        XCTAssertFalse(context.detail.isEmpty)
        XCTAssertTrue(context.fileURLs.isEmpty)
    }

    func testContextFactoryClassifiesFilesAndAdvertisesRegistryActions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OrbitContextTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("notes.txt")
        try Data("local test".utf8).write(to: file)
        let context = await MainActor.run {
            ContextDetectionEngine().context(forFileURLs: [file], source: "finder-sync", confidence: 0.99)
        }
        XCTAssertEqual(context.kind, .document)
        XCTAssertEqual(context.source, "finder-sync")
        XCTAssertEqual(context.metadata["filename"], "notes.txt")
        XCTAssertTrue(context.supportedActionIDs.contains("duplicate"))
        XCTAssertTrue(context.supportedActionIDs.contains("choose-file"))
    }

    func testImageContextClassificationDoesNotDecodeImagePixels() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OrbitImageContext-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let imageURL = root.appendingPathComponent("fixture.png")
        let bitmap = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let destination = CGImageDestinationCreateWithURL(imageURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, bitmap.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let context = await MainActor.run {
            ContextDetectionEngine().context(forFileURLs: [imageURL], source: "file-picker", confidence: 0.99)
        }
        XCTAssertEqual(context.kind, .image)
        XCTAssertEqual(context.source, "file-picker")
        XCTAssertEqual(context.metadata["filename"], "fixture.png")
        XCTAssertNil(context.metadata["pixelWidth"])
        XCTAssertNil(context.metadata["pixelHeight"])
        let actionIDs = await MainActor.run { ActionRegistry.shared.available(for: context).map(\.id) }
        XCTAssertTrue(actionIDs.contains("convert-image"))
        XCTAssertTrue(actionIDs.contains("compress-image"))
    }

    func testActionRegistryFiltersByContext() async {
        await MainActor.run {
            let registry = ActionRegistry.shared
            let imageActions = registry.available(for: OrbitContext(kind: .image, detail: ""))
            XCTAssertTrue(imageActions.contains { $0.id == "image-to-pdf" })
            let textActions = registry.available(for: OrbitContext(kind: .text, detail: ""))
            XCTAssertFalse(textActions.contains { $0.id == "image-to-pdf" })
            XCTAssertTrue(textActions.contains { $0.id == "choose-file" })
        }
    }

    @MainActor
    func testTextStatisticsAreDeterministic() {
        XCTAssertEqual(TextActionExecutor.statistics("Orbit is local.\nRadial actions."), "5 words · 31 characters · 2 lines")
    }

    func testURLCleanerRemovesTrackingAndPreservesUsefulQuery() {
        let url = URLActionExecutor.cleanedURL("https://example.com/page?utm_source=mail&q=orbit&fbclid=123")
        XCTAssertEqual(url?.absoluteString, "https://example.com/page?q=orbit")
    }

    func testImageConversionsResizeAndPDFAreValidAndDoNotReplaceSource() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OrbitTests-\(UUID().uuidString)", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("fixture.png")
        let context = CGContext(data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
        let image = context.makeImage()!
        let sourceWriter = CGImageDestinationCreateWithURL(source as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(sourceWriter, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(sourceWriter))
        XCTAssertNotNil(CGImageSourceCreateWithURL(source as CFURL, nil), "The generated PNG fixture must be readable by ImageIO")
        let originalData = try Data(contentsOf: source)

        let converted = try ImageProcessingEngine.convertImage(source, outputTypeIdentifier: UTType.jpeg.identifier, outputDirectory: output)
        let resized = try ImageProcessingEngine.resizeToHalf(source, outputDirectory: output)
        let compressed = try ImageProcessingEngine.compressJPEG(source, outputDirectory: output)
        let pdf = try ImageProcessingEngine.imageToPDF(source, outputDirectory: output)

        XCTAssertEqual(try Data(contentsOf: source), originalData)
        XCTAssertEqual(CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(converted as CFURL, nil)!, 0, nil)?.width, 4)
        let resizedImage = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(resized as CFURL, nil)!, 0, nil)
        XCTAssertEqual(resizedImage?.width, 2)
        XCTAssertEqual(resizedImage?.height, 1)
        XCTAssertEqual(CGImageSourceGetCount(CGImageSourceCreateWithURL(compressed as CFURL, nil)!), 1)
        XCTAssertEqual(PDFDocument(url: pdf)?.pageCount, 1)
        let renderedPages = try PDFProcessingEngine.renderPagesAsPNG(pdf, outputDirectory: output)
        XCTAssertEqual(renderedPages.count, 1)
        XCTAssertGreaterThan(CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(renderedPages[0] as CFURL, nil)!, 0, nil)?.width ?? 0, 0)

        let secondConversion = try ImageProcessingEngine.convertImage(source, outputTypeIdentifier: UTType.jpeg.identifier, outputDirectory: output)
        XCTAssertNotEqual(secondConversion, converted)
        XCTAssertTrue(secondConversion.lastPathComponent.contains("-2"))
    }

    func testDuplicateFolderZIPAndSizeAreRealAndPreserveInput() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OrbitFileTests-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("sample-folder", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let contents = Data("local fixture".utf8)
        try contents.write(to: folder.appendingPathComponent("note.txt"))

        XCTAssertEqual(try FileActionExecutor.calculateFolderSize(folder), Int64(contents.count))
        let duplicate = try FileActionExecutor.duplicateItem(folder, into: output)
        XCTAssertEqual(try Data(contentsOf: duplicate.appendingPathComponent("note.txt")), contents)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("note.txt")), contents)
        let archive = try FileActionExecutor.zipItem(folder, into: output)
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))
        XCTAssertGreaterThan((try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0, 0)
    }
}
