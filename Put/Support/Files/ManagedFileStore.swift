import Foundation

/// Local managed-copy storage root for Store Copies mode and relinked files.
nonisolated final class ManagedFileStore {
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

    func exists(relativePath: String) -> Bool {
        fileManager.fileExists(atPath: url(forRelativePath: relativePath).path)
    }

    func makeStagingDirectory(groupID: UUID) throws -> URL {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let staging = rootURL.appendingPathComponent(
            ".staging-\(groupID.uuidString)",
            isDirectory: true
        )
        if fileManager.fileExists(atPath: staging.path) {
            try fileManager.removeItem(at: staging)
        }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        return staging
    }

    func copyItem(at source: URL, to destination: URL) throws {
        let parent = destination.deletingLastPathComponent()
        try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
        try fileManager.copyItem(at: source, to: destination)
    }

    func commit(staging: URL, groupID: UUID) throws {
        let finalGroup = groupURL(for: groupID)
        if fileManager.fileExists(atPath: finalGroup.path) {
            try fileManager.removeItem(at: finalGroup)
        }
        try fileManager.moveItem(at: staging, to: finalGroup)
    }

    func delete(_ url: URL) {
        try? fileManager.removeItem(at: url)
    }

    /// Recursive byte count for a file or directory (including package contents).
    func byteCount(at url: URL) -> Int {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return 0
        }
        if !isDirectory.boolValue {
            return fileSize(at: url)
        }
        var total = 0
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: []
        )
        while let child = enumerator?.nextObject() as? URL {
            guard let values = try? child.resourceValues(forKeys: Set(keys)),
                values.isRegularFile == true
            else {
                continue
            }
            total += values.fileSize ?? 0
        }
        return total
    }

    private func fileSize(at url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        if let size = values?.fileSize {
            return size
        }
        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        return (attributes?[.size] as? NSNumber)?.intValue ?? 0
    }
}
