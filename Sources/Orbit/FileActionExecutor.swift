import AppKit
import Foundation

private enum FileActionError: LocalizedError {
    case invalidArchive
    var errorDescription: String? { "The generated ZIP archive failed validation." }
}

enum FileActionExecutor {
    private static var outputDirectory: URL {
        let saved = UserDefaults.standard.string(forKey: "orbit.outputDirectory")
        return URL(fileURLWithPath: saved ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.path, isDirectory: true)
    }

    @MainActor static func duplicate(_ source: URL?) async -> String {
        guard let source else { return "Select one file or folder first." }
        do {
            let directory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) { try duplicateItem(source, into: directory) }.value
            NSWorkspace.shared.activateFileViewerSelecting([output])
            return "Created copy \(output.lastPathComponent)"
        } catch { return "Could not duplicate item: \(error.localizedDescription)" }
    }

    @MainActor static func folderSize(_ source: URL?) async -> String {
        guard let source else { return "Select a folder first." }
        do {
            let bytes = try await Task.detached(priority: .userInitiated) { try calculateFolderSize(source) }.value
            return "\(source.lastPathComponent)\n\(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)) total"
        } catch { return "Could not calculate folder size: \(error.localizedDescription)" }
    }

    @MainActor static func zip(_ source: URL?) async -> String {
        guard let source else { return "Select one file or folder first." }
        do {
            let directory = outputDirectory
            let output = try await Task.detached(priority: .userInitiated) { try zipItem(source, into: directory) }.value
            NSWorkspace.shared.activateFileViewerSelecting([output])
            return "Created archive \(output.lastPathComponent)"
        } catch { return "Could not create archive: \(error.localizedDescription)" }
    }

    static func duplicateItem(_ source: URL, into directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let ext = source.pathExtension
        let stem = source.deletingPathExtension().lastPathComponent
        var index = 1
        var candidate: URL
        repeat {
            let suffix = index == 1 ? "-copy" : "-copy-\(index)"
            candidate = directory.appendingPathComponent(stem + suffix)
            if !ext.isEmpty { candidate.appendPathExtension(ext) }
            index += 1
        } while FileManager.default.fileExists(atPath: candidate.path)
        try FileManager.default.copyItem(at: source, to: candidate)
        return candidate
    }

    static func calculateFolderSize(_ folder: URL) throws -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey], options: [.skipsHiddenFiles]) else {
            throw CocoaError(.fileReadNoPermission)
        }
        var total: Int64 = 0
        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { throw CancellationError() }
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values.isRegularFile == true { total += Int64(values.fileSize ?? 0) }
        }
        return total
    }

    static func zipItem(_ source: URL, into directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let base = source.lastPathComponent + ".zip"
        var output = directory.appendingPathComponent(base)
        var index = 2
        while FileManager.default.fileExists(atPath: output.path) {
            output = directory.appendingPathComponent("\(source.lastPathComponent)-\(index).zip")
            index += 1
        }
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        zip.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", source.path, output.path]
        try zip.run(); zip.waitUntilExit()
        guard zip.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path) else {
            try? FileManager.default.removeItem(at: output)
            throw CocoaError(.fileWriteUnknown)
        }
        let verify = Process()
        verify.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        verify.arguments = ["-tqq", output.path]
        verify.standardOutput = FileHandle.nullDevice; verify.standardError = FileHandle.nullDevice
        try verify.run(); verify.waitUntilExit()
        guard verify.terminationStatus == 0 else {
            try? FileManager.default.removeItem(at: output)
            throw FileActionError.invalidArchive
        }
        return output
    }
}
