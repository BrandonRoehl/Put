import Foundation

/// Seam for local managed-copy storage used by capture staging, relinking, and resolution.
nonisolated protocol ManagedFileStoring: AnyObject {
    var rootURL: URL { get }
    func groupURL(for groupID: UUID) -> URL
    func url(forRelativePath relativePath: String) -> URL
    func stagingURL(for groupID: UUID) -> URL
    func exists(relativePath: String) -> Bool
    func makeStagingDirectory(groupID: UUID) throws -> URL
    func copyItem(at source: URL, to destination: URL) throws
    func commit(staging: URL, groupID: UUID) throws
    func delete(_ url: URL)
    func byteCount(at url: URL) throws -> Int
}

/// Local managed-copy storage root for Store Copies mode and relinked files.
///
/// `@unchecked Sendable`: only an immutable root URL and Foundation `FileManager` are stored;
/// each transaction operates on disjoint UUID-named staging/final groups.
nonisolated final class ManagedFileStore: ManagedFileStoring, @unchecked Sendable {
    let rootURL: URL
    let fileManager: FileManager

    init(rootURL: URL, fileManager: FileManager = .default) {
        self.rootURL = rootURL
        self.fileManager = fileManager
    }

    func groupURL(for groupID: UUID) -> URL {
        rootURL.appendingPathComponent(groupID.uuidString, isDirectory: true)
    }

    func url(forRelativePath relativePath: String) -> URL {
        rootURL.appendingPathComponent(relativePath)
    }

    func stagingURL(for groupID: UUID) -> URL {
        rootURL.appendingPathComponent(
            ".staging-\(groupID.uuidString)",
            isDirectory: true
        )
    }

    func exists(relativePath: String) -> Bool {
        fileManager.fileExists(atPath: url(forRelativePath: relativePath).path)
    }

    func makeStagingDirectory(groupID: UUID) throws -> URL {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let staging = stagingURL(for: groupID)
        if fileManager.fileExists(atPath: staging.path) {
            try fileManager.removeItem(at: staging)
        }
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            delete(staging)
            throw error
        }
        return staging
    }

    func copyItem(at source: URL, to destination: URL) throws {
        let parent = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        try fileManager.copyItem(at: source, to: destination)
    }

    func commit(staging: URL, groupID: UUID) throws {
        let finalGroup = groupURL(for: groupID)
        guard !fileManager.fileExists(atPath: finalGroup.path) else {
            throw FileReferenceError.storageFailed
        }
        try fileManager.moveItem(at: staging, to: finalGroup)
    }

    func delete(_ url: URL) {
        try? fileManager.removeItem(at: url)
    }

    /// Recursive byte count for a file or directory (including package contents).
    func byteCount(at url: URL) throws -> Int {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return 0
        }
        if !isDirectory.boolValue {
            return try fileSize(at: url)
        }
        var total = 0
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard
            let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: []
            )
        else {
            throw FileReferenceError.storageFailed
        }
        while let child = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            let values = try child.resourceValues(forKeys: keys)
            guard values.isRegularFile == true else {
                continue
            }
            total += values.fileSize ?? 0
        }
        return total
    }

    private func fileSize(at url: URL) throws -> Int {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values.fileSize {
            return size
        }
        let attributes = try fileManager.attributesOfItem(atPath: url.path)
        return (attributes[.size] as? NSNumber)?.intValue ?? 0
    }
}
