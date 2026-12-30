import Foundation
import UniformTypeIdentifiers

nonisolated enum ImageFileExportError: Error, Equatable, Sendable {
    case missingSnapshot
    case noUsableImage
    case writeFailed
}

/// Injectable seam that writes deterministic image files derived from an image Register.
nonisolated protocol ImageFileExporting: Sendable {
    /// Returns a mapping from pasteboard item index to the exported file URL.
    /// Only image items are included; non-image items are left untouched.
    @concurrent
    func exportImageFiles(for register: RegisterSnapshot) async throws -> [Int: URL]
}

/// Maintenance seam for derived image export files: tracks files still referenced
/// by the system pasteboard and cleans up exports for deleted/evicted Registers.
nonisolated protocol ImageExportMaintaining: Sendable {
    func recordPasteboardSnapshot(_ snapshot: PasteboardSnapshot)
    func removeExports(for registerIDs: [UUID])
    func sweepOrphanExports(keeping registerIDs: Set<UUID>)
}

/// Deterministic primary-image representation selection and filename extension rules.
nonisolated enum ImageFileExportSelection {
    struct PrimaryImage: Equatable, Sendable {
        var representationType: String
        var data: Data
        var fileExtension: String
    }

    /// PNG first, then JPEG, HEIC/HEIF, TIFF, then the first image-conforming representation.
    static func primaryImage(in item: PasteboardItemSnapshot) -> PrimaryImage? {
        guard RegisterKindClassifier.kind(for: item) == .image else { return nil }
        var best: (rank: Int, index: Int, representation: PasteboardRepresentationSnapshot)?
        for (index, representation) in item.representations.enumerated() {
            guard let rank = rank(for: representation) else { continue }
            if let current = best, (current.rank, current.index) <= (rank, index) {
                continue
            }
            best = (rank, index, representation)
        }
        guard let representation = best?.representation else { return nil }
        let utType = resolvedUTType(for: representation.type)
        return PrimaryImage(
            representationType: representation.type,
            data: representation.data,
            fileExtension: filenameExtension(for: representation.type, utType: utType)
        )
    }

    static func resolvedUTType(for type: String) -> UTType? {
        switch type {
        case "Apple PNG pasteboard type":
            return .png
        case "Apple TIFF pasteboard type", "NSImagePboardType":
            return .tiff
        default:
            return UTType(type)
        }
    }

    static func isImageType(_ type: String) -> Bool {
        if PasteboardTypeName.imageTypes.contains(type) { return true }
        guard let utType = resolvedUTType(for: type) else { return false }
        return utType.conforms(to: .image)
    }

    static func filenameExtension(for type: String, utType: UTType?) -> String {
        if let preferred = utType?.preferredFilenameExtension, !preferred.isEmpty {
            return preferred.lowercased()
        }
        if let known = knownExtensions[type] {
            return known
        }
        if let utType {
            if utType.conforms(to: .png) { return "png" }
            if utType.conforms(to: .jpeg) { return "jpeg" }
            if utType.conforms(to: .heic) { return "heic" }
            if utType.conforms(to: .heif) { return "heif" }
            if utType.conforms(to: .tiff) { return "tiff" }
            if utType.conforms(to: .gif) { return "gif" }
            if utType.conforms(to: .bmp) { return "bmp" }
            if utType.conforms(to: .ico) { return "ico" }
        }
        return "png"
    }

    private static func rank(for representation: PasteboardRepresentationSnapshot) -> Int? {
        guard !representation.data.isEmpty, isImageType(representation.type) else { return nil }
        let utType = resolvedUTType(for: representation.type)
        if utType?.conforms(to: .png) == true { return 0 }
        if utType?.conforms(to: .jpeg) == true { return 1 }
        if utType?.conforms(to: .heic) == true || utType?.conforms(to: .heif) == true { return 2 }
        if utType?.conforms(to: .tiff) == true { return 3 }
        return 4
    }

    private static let knownExtensions: [String: String] = [
        "public.png": "png",
        "Apple PNG pasteboard type": "png",
        "public.jpeg": "jpeg",
        "public.heic": "heic",
        "public.heif": "heif",
        "public.tiff": "tiff",
        "Apple TIFF pasteboard type": "tiff",
        "NSImagePboardType": "tiff",
        "public.gif": "gif",
        "public.bmp": "bmp",
        "public.ico": "ico",
        "public.image": "png",
    ]
}

/// Local managed image-export cache under a dedicated application-support directory.
///
/// `@unchecked Sendable` invariant: the root URL and `FileManager` are immutable,
/// all file work is serialized by `operationLock` so cleanup cannot race an active
/// export, and the in-use/pending cleanup state is synchronized with `lock`.
nonisolated final class LocalImageFileExporter: ImageFileExporting, ImageExportMaintaining,
    @unchecked Sendable
{
    let rootURL: URL
    let fileManager: FileManager
    private let lock = NSLock()
    private let operationLock = NSRecursiveLock()
    private var inUsePaths: Set<String> = []
    private var pendingCleanupDirectories: Set<URL> = []

    init(rootURL: URL, fileManager: FileManager = .default) {
        self.rootURL = rootURL
        self.fileManager = fileManager
    }

    func directoryURL(for registerID: UUID) -> URL {
        rootURL.appendingPathComponent(registerID.uuidString, isDirectory: true)
    }

    func fileURL(
        for registerID: UUID,
        itemIndex: Int,
        fileExtension: String
    ) -> URL {
        directoryURL(for: registerID)
            .appendingPathComponent("\(itemIndex).\(fileExtension)")
    }

    @concurrent
    func exportImageFiles(for register: RegisterSnapshot) async throws -> [Int: URL] {
        try Task.checkCancellation()
        return try exportImageFilesSync(for: register)
    }

    private func exportImageFilesSync(for register: RegisterSnapshot) throws -> [Int: URL] {
        operationLock.lock()
        defer { operationLock.unlock() }
        try Task.checkCancellation()
        guard register.kind == .image else { return [:] }
        guard let snapshot = register.capturedSnapshot else {
            throw ImageFileExportError.missingSnapshot
        }
        var selections: [(index: Int, image: ImageFileExportSelection.PrimaryImage)] = []
        for (index, item) in snapshot.items.enumerated() {
            try Task.checkCancellation()
            guard let image = ImageFileExportSelection.primaryImage(in: item) else { continue }
            selections.append((index, image))
        }
        try Task.checkCancellation()
        guard !selections.isEmpty else { throw ImageFileExportError.noUsableImage }

        let directory = directoryURL(for: register.id)
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw ImageFileExportError.writeFailed
        }

        var exported: [Int: URL] = [:]
        for selection in selections {
            try Task.checkCancellation()
            let url = fileURL(
                for: register.id,
                itemIndex: selection.index,
                fileExtension: selection.image.fileExtension
            )
            if let existing = try? Data(contentsOf: url), existing == selection.image.data {
                exported[selection.index] = url
                continue
            }
            try Task.checkCancellation()
            do {
                try selection.image.data.write(to: url, options: .atomic)
            } catch {
                throw ImageFileExportError.writeFailed
            }
            try Task.checkCancellation()
            exported[selection.index] = url
        }
        try Task.checkCancellation()
        return exported
    }

    func recordPasteboardSnapshot(_ snapshot: PasteboardSnapshot) {
        let paths = Set(snapshot.fileOccurrences.map { $0.url.standardizedFileURL.path })
        let directories: [URL] = lock.withLock {
            inUsePaths = paths
            return Array(pendingCleanupDirectories)
        }
        for directory in directories {
            cleanupDirectory(directory)
        }
    }

    func removeExports(for registerIDs: [UUID]) {
        for registerID in registerIDs {
            cleanupDirectory(directoryURL(for: registerID))
        }
    }

    func sweepOrphanExports(keeping registerIDs: Set<UUID>) {
        guard fileManager.fileExists(atPath: rootURL.path) else { return }
        let entries =
            (try? fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil
            )) ?? []
        for entry in entries {
            guard let registerID = UUID(uuidString: entry.lastPathComponent),
                !registerIDs.contains(registerID)
            else {
                continue
            }
            cleanupDirectory(entry)
        }
    }

    private func cleanupDirectory(_ directory: URL) {
        operationLock.lock()
        defer { operationLock.unlock() }
        guard fileManager.fileExists(atPath: directory.path) else {
            _ = lock.withLock { pendingCleanupDirectories.remove(directory) }
            return
        }
        let protected = lock.withLock { inUsePaths }
        let contents =
            (try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )) ?? []
        var hasProtectedFile = false
        for url in contents {
            if protected.contains(url.standardizedFileURL.path) {
                hasProtectedFile = true
                continue
            }
            try? fileManager.removeItem(at: url)
        }
        if hasProtectedFile {
            _ = lock.withLock { pendingCleanupDirectories.insert(directory) }
        } else {
            try? fileManager.removeItem(at: directory)
            _ = lock.withLock { pendingCleanupDirectories.remove(directory) }
        }
    }
}
