import Foundation

nonisolated extension LocalFileReferenceService {
    /// Nonisolated, Sendable commit-planning seam. Marked `@concurrent` so
    /// bookmark resolution, security-scoped access checks, managed-copy
    /// existence checks, and snapshot construction never run on MainActor.
    @concurrent
    func resolvedCommitSnapshot(for register: RegisterSnapshot) async -> PasteboardSnapshot? {
        guard !Task.isCancelled else { return nil }
        return resolvedSnapshot(for: register)
    }

    /// Any unresolved, deleted, or missing managed-copy reference.
    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference] {
        guard let metadata = register.localMetadata else { return [] }
        return metadata.files.enumerated().compactMap { index, file in
            guard resolvedURL(for: file) == nil else { return nil }
            return MissingFileReference(index: index, displayName: file.displayName)
        }
    }

    /// Builds the restored snapshot with resolved URLs; nil when any reference is missing.
    func resolvedSnapshot(for register: RegisterSnapshot) -> PasteboardSnapshot? {
        guard let snapshot = register.capturedSnapshot else { return nil }
        guard let metadata = register.localMetadata, !metadata.files.isEmpty else {
            return snapshot
        }
        let resolvedURLs = metadata.files.map { resolvedURL(for: $0) }
        guard !resolvedURLs.contains(where: { $0 == nil }) else { return nil }
        var replacements: [RepresentationKey: [Int: URL]] = [:]
        for (index, file) in metadata.files.enumerated() {
            guard let url = resolvedURLs[index] else { return nil }
            let key = RepresentationKey(
                itemIndex: file.itemIndex,
                representationIndex: file.representationIndex
            )
            replacements[key, default: [:]][file.elementIndex] = url
        }
        var resolved = snapshot
        for (key, urls) in replacements {
            guard resolved.items.indices.contains(key.itemIndex),
                resolved.items[key.itemIndex].representations.indices.contains(
                    key.representationIndex)
            else {
                continue
            }
            let representation =
                resolved.items[key.itemIndex].representations[key.representationIndex]
            resolved.items[key.itemIndex].representations[key.representationIndex] =
                PasteboardItemSnapshot.replacingFileURLs(
                    in: representation,
                    elementURLs: urls
                )
        }
        return resolved
    }

    /// Resolves one file reference without changing metadata.
    func resolvedURL(for file: FileReferenceMetadata) -> URL? {
        switch file.kind {
        case .securityScopedBookmark(let bookmark):
            guard let resolution = try? bookmarks.resolve(bookmark) else { return nil }
            let started = bookmarks.startAccessing(resolution.url)
            defer {
                if started { bookmarks.stopAccessing(resolution.url) }
            }
            guard fileManager.fileExists(atPath: resolution.url.path) else { return nil }
            return resolution.url
        case .managedCopy(let relativePath):
            let url = managed.url(forRelativePath: relativePath)
            guard fileManager.fileExists(atPath: url.path) else { return nil }
            return url
        }
    }

    /// Relinks one missing reference and persists the updated Register.
    @MainActor
    @discardableResult
    func relink(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL,
        in store: any PutStore
    ) throws -> RegisterSnapshot {
        guard let register = try store.register(id: registerID) else {
            throw FileReferenceError.registerNotFound
        }
        let updated = try updatedRegister(
            relinking: register,
            referenceIndex: referenceIndex,
            to: url
        )
        guard
            RegisterByteAccounting.persistedBytes(for: updated)
                <= RegisterByteAccounting.maxPersistedBytes
        else {
            discardRelinkedManagedCopy(in: updated, index: referenceIndex)
            throw FileReferenceError.tooLarge
        }
        try store.saveRegister(updated)
        return updated
    }

    /// Returns a Register with exactly one reference relinked to a new file URL.
    @MainActor
    func updatedRegister(
        relinking register: RegisterSnapshot,
        referenceIndex: Int,
        to url: URL
    ) throws -> RegisterSnapshot {
        guard var metadata = register.localMetadata,
            metadata.files.indices.contains(referenceIndex)
        else {
            throw FileReferenceError.missingReference
        }
        guard fileManager.fileExists(atPath: url.path) else {
            throw FileReferenceError.missingSource
        }
        guard var snapshot = register.capturedSnapshot else {
            throw FileReferenceError.missingSnapshot
        }
        var file = metadata.files[referenceIndex]
        switch file.kind {
        case .securityScopedBookmark:
            do {
                file.kind = .securityScopedBookmark(
                    try bookmarks.createBookmark(for: url)
                )
            } catch {
                throw FileReferenceError.storageFailed
            }
            file.managedByteCount = 0
        case .managedCopy:
            let copied = try copyRelinkedItem(from: url)
            file.kind = .managedCopy(relativePath: copied.path)
            file.managedByteCount = copied.bytes
        }
        file.displayName = displayName(for: url)
        file.originalPath = url.path
        metadata.files[referenceIndex] = file
        let occurrence = PasteboardFileOccurrence(
            itemIndex: file.itemIndex,
            representationIndex: file.representationIndex,
            elementIndex: file.elementIndex,
            url: url
        )
        snapshot = snapshot.replacingFileURL(occurrence: occurrence, with: url)
        guard let metadataPayload = try? JSONEncoder().encode(metadata),
            let snapshotPayload = try? JSONEncoder().encode(snapshot)
        else {
            throw FileReferenceError.storageFailed
        }
        var updated = register
        updated.localMetadataPayload = metadataPayload
        updated.snapshotPayload = snapshotPayload
        updated.text = snapshot.plainTextProjection ?? register.text
        updated.updatedAt = Date()
        return updated
    }
}

private extension LocalFileReferenceService {
    struct RepresentationKey: Hashable {
        var itemIndex: Int
        var representationIndex: Int
    }

    func copyRelinkedItem(from url: URL) throws -> (path: String, bytes: Int) {
        let groupID = UUID()
        let staging: URL
        do {
            staging = try managed.makeStagingDirectory(groupID: groupID)
        } catch {
            throw FileReferenceError.storageFailed
        }
        let name = displayName(for: url)
        let relativeInGroup = "0/\(name)"
        let destination = staging.appendingPathComponent(relativeInGroup)
        do {
            try managed.copyItem(at: url, to: destination)
            let bytes = try managed.byteCount(at: destination)
            try managed.commit(staging: staging, groupID: groupID)
            return ("\(groupID.uuidString)/\(relativeInGroup)", bytes)
        } catch {
            managed.delete(staging)
            throw FileReferenceError.storageFailed
        }
    }

    func discardRelinkedManagedCopy(in register: RegisterSnapshot, index: Int) {
        guard let metadata = register.localMetadata,
            metadata.files.indices.contains(index),
            case .managedCopy(let relativePath) = metadata.files[index].kind,
            let group = relativePath.split(separator: "/").first
        else {
            return
        }
        managed.delete(managed.url(forRelativePath: String(group)))
    }
}
