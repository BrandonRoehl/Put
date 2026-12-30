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
    ///
    /// MainActor owns the canonical Register read, validation, byte-cap decision, and save.
    /// Bookmark creation, managed staging/copying/byte counting, finalization, and cleanup
    /// execute through the nonisolated preparation seam. The persisted Register identity is
    /// revalidated before saving so an overlapping relink cannot write stale metadata.
    @MainActor
    @discardableResult
    func relink(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL,
        in store: any PutStore
    ) async throws -> RegisterSnapshot {
        try Task.checkCancellation()
        guard let base = try store.register(id: registerID) else {
            throw FileReferenceError.registerNotFound
        }
        guard let metadata = base.localMetadata,
            metadata.files.indices.contains(referenceIndex)
        else {
            throw FileReferenceError.missingReference
        }
        guard let baseSnapshot = base.capturedSnapshot else {
            throw FileReferenceError.missingSnapshot
        }
        let preparation = relinkPreparation
        let staged: StagedFileCapture
        do {
            staged = try await preparation.prepareRelink(
                FileRelinkPreparationInput(
                    register: base,
                    referenceIndex: referenceIndex,
                    replacementURL: url,
                    groupID: UUID()
                )
            )
        } catch let error as CancellationError {
            throw error
        } catch let error as FileReferenceError {
            throw error
        } catch {
            throw FileReferenceError.storageFailed
        }
        if Task.isCancelled {
            await preparation.discardStaged(staged)
            throw CancellationError()
        }
        let updated: RegisterSnapshot
        do {
            updated = try makeUpdatedRegister(
                from: base,
                snapshot: baseSnapshot,
                metadata: staged.metadata,
                referenceIndex: referenceIndex,
                replacementURL: url
            )
        } catch {
            await preparation.discardStaged(staged)
            throw error
        }
        guard RegisterByteAccounting.persistedBytes(for: updated) <= byteCap else {
            await preparation.discardStaged(staged)
            throw FileReferenceError.tooLarge
        }
        let finalized: FinalizedFileCapture
        do {
            finalized = try await preparation.finalize(staged)
        } catch {
            await preparation.discardStaged(staged)
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            if let fileError = error as? FileReferenceError {
                throw fileError
            }
            throw FileReferenceError.storageFailed
        }
        if Task.isCancelled {
            await preparation.discardFinalized(finalized)
            throw CancellationError()
        }
        let current: RegisterSnapshot?
        do {
            current = try store.register(id: registerID)
        } catch {
            await preparation.discardFinalized(finalized)
            throw error
        }
        guard let current else {
            await preparation.discardFinalized(finalized)
            throw FileReferenceError.registerNotFound
        }
        guard current == base else {
            await preparation.discardFinalized(finalized)
            throw CancellationError()
        }
        do {
            try store.saveRegister(updated)
        } catch {
            await preparation.discardFinalized(finalized)
            throw error
        }
        return updated
    }

    /// Builds the updated Register value on MainActor from immutable staged metadata.
    func makeUpdatedRegister(
        from register: RegisterSnapshot,
        snapshot: PasteboardSnapshot,
        metadata: LocalRegisterMetadata?,
        referenceIndex: Int,
        replacementURL url: URL
    ) throws -> RegisterSnapshot {
        guard let metadata, metadata.files.indices.contains(referenceIndex) else {
            throw FileReferenceError.storageFailed
        }
        let file = metadata.files[referenceIndex]
        let occurrence = PasteboardFileOccurrence(
            itemIndex: file.itemIndex,
            representationIndex: file.representationIndex,
            elementIndex: file.elementIndex,
            url: url
        )
        let updatedSnapshot = snapshot.replacingFileURL(occurrence: occurrence, with: url)
        guard let metadataPayload = try? JSONEncoder().encode(metadata),
            let snapshotPayload = try? JSONEncoder().encode(updatedSnapshot)
        else {
            throw FileReferenceError.storageFailed
        }
        var updated = register
        updated.localMetadataPayload = metadataPayload
        updated.snapshotPayload = snapshotPayload
        updated.text = updatedSnapshot.plainTextProjection ?? register.text
        updated.updatedAt = Date()
        return updated
    }
}

private extension LocalFileReferenceService {
    struct RepresentationKey: Hashable {
        var itemIndex: Int
        var representationIndex: Int
    }
}
