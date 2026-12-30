import Foundation

/// File capture, health, relink, and restore service seam.
nonisolated protocol FileReferenceServicing: AnyObject, FileCapturePreparing {
    /// Narrow Sendable resolver that commit planning may call off MainActor.
    var commitFileResolver: any CommitFileResolving { get }
    nonisolated func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference]
    @MainActor
    @discardableResult
    func relink(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL,
        in store: any PutStore
    ) async throws -> RegisterSnapshot
}

/// Stores file references or managed copies and resolves them for restore.
///
/// The service holds immutable injected providers. File capture preparation, relink
/// preparation, and commit resolution are nonisolated; managed staging/finalization work
/// crosses immutable `Sendable` values so no mutable transaction is shared between executors.
///
/// `@unchecked Sendable` invariant: all stored collaborators are immutable references
/// configured at initialization and the service holds no mutable state. Nonisolated
/// resolution only calls the bookmark provider, managed-file path lookup, and
/// thread-safe `FileManager` existence checks; the MainActor relink entry validates
/// immutable snapshot values and delegates all file staging to the nonisolated seam.
nonisolated final class LocalFileReferenceService: FileReferenceServicing, MissingReferenceChecking,
    CommitFileResolving, FileRelinkPreparing, @unchecked Sendable
{
    nonisolated let bookmarks: any BookmarkProviding
    nonisolated let managed: any ManagedFileStoring
    nonisolated(unsafe) let fileManager: FileManager
    nonisolated let byteCap: Int
    private nonisolated let injectedRelinkPreparation: (any FileRelinkPreparing)?

    init(
        bookmarks: any BookmarkProviding,
        managed: any ManagedFileStoring,
        fileManager: FileManager = .default,
        byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
        fileRelinkPreparation: (any FileRelinkPreparing)? = nil
    ) {
        self.bookmarks = bookmarks
        self.managed = managed
        self.fileManager = fileManager
        self.byteCap = byteCap
        self.injectedRelinkPreparation = fileRelinkPreparation
    }

    var commitFileResolver: any CommitFileResolving { self }

    nonisolated var relinkPreparation: any FileRelinkPreparing {
        injectedRelinkPreparation ?? self
    }

    /// Nonisolated relink staging for one replacement URL. Reuses the capture
    /// bookmark/managed-copy preparation and cleanup rules without touching the store.
    @concurrent
    func prepareRelink(
        _ input: FileRelinkPreparationInput
    ) async throws -> StagedFileCapture {
        try Task.checkCancellation()
        guard var metadata = input.register.localMetadata,
            metadata.files.indices.contains(input.referenceIndex)
        else {
            throw FileReferenceError.missingReference
        }
        guard fileManager.fileExists(atPath: input.replacementURL.path) else {
            throw FileReferenceError.missingSource
        }
        guard input.register.capturedSnapshot != nil else {
            throw FileReferenceError.missingSnapshot
        }
        let file = metadata.files[input.referenceIndex]
        let occurrence = PasteboardFileOccurrence(
            itemIndex: file.itemIndex,
            representationIndex: file.representationIndex,
            elementIndex: file.elementIndex,
            url: input.replacementURL
        )
        let staged: StagedFileCapture
        switch file.kind {
        case .securityScopedBookmark:
            staged = try prepareReferences([occurrence])
        case .managedCopy:
            staged = try prepareManagedCopies([occurrence], groupID: input.groupID)
        }
        guard let replacement = staged.metadata?.files.first else {
            throw FileReferenceError.storageFailed
        }
        metadata.files[input.referenceIndex] = replacement
        return StagedFileCapture(
            metadata: metadata,
            managedGroup: staged.managedGroup
        )
    }

    func displayName(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? "File" : name
    }

    @concurrent
    func prepare(
        _ input: FileCapturePreparationInput
    ) async throws -> StagedFileCapture {
        try Task.checkCancellation()
        let occurrences = input.snapshot.fileOccurrences
        guard !occurrences.isEmpty else {
            return StagedFileCapture(metadata: nil)
        }
        switch input.mode {
        case .reference:
            return try prepareReferences(occurrences)
        case .storeCopies:
            return try prepareManagedCopies(occurrences, groupID: input.groupID)
        }
    }

    @concurrent
    func finalize(
        _ staged: StagedFileCapture
    ) async throws -> FinalizedFileCapture {
        guard let group = staged.managedGroup else {
            try Task.checkCancellation()
            return FinalizedFileCapture(metadata: staged.metadata)
        }
        if Task.isCancelled {
            managed.delete(group.stagingURL)
            throw CancellationError()
        }
        do {
            try managed.commit(staging: group.stagingURL, groupID: group.groupID)
        } catch {
            managed.delete(group.stagingURL)
            throw FileReferenceError.storageFailed
        }
        return FinalizedFileCapture(
            metadata: staged.metadata,
            managedGroup: FinalizedManagedFileGroup(
                groupID: group.groupID,
                finalURL: group.finalURL
            )
        )
    }

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async {
        guard let group = staged.managedGroup else { return }
        managed.delete(group.stagingURL)
    }

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async {
        guard let group = finalized.managedGroup else { return }
        managed.delete(group.finalURL)
    }
}

private extension LocalFileReferenceService {
    func prepareReferences(
        _ occurrences: [PasteboardFileOccurrence]
    ) throws -> StagedFileCapture {
        var files: [FileReferenceMetadata] = []
        for occurrence in occurrences {
            try Task.checkCancellation()
            let bookmark: Data
            do {
                bookmark = try bookmarks.createBookmark(for: occurrence.url)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw FileReferenceError.storageFailed
            }
            files.append(
                FileReferenceMetadata(
                    itemIndex: occurrence.itemIndex,
                    representationIndex: occurrence.representationIndex,
                    elementIndex: occurrence.elementIndex,
                    displayName: displayName(for: occurrence.url),
                    originalPath: occurrence.url.path,
                    kind: .securityScopedBookmark(bookmark)
                )
            )
        }
        return StagedFileCapture(
            metadata: LocalRegisterMetadata(storageMode: .reference, files: files)
        )
    }

    func prepareManagedCopies(
        _ occurrences: [PasteboardFileOccurrence],
        groupID: UUID
    ) throws -> StagedFileCapture {
        let staging: URL
        do {
            staging = try managed.makeStagingDirectory(groupID: groupID)
        } catch is CancellationError {
            managed.delete(managed.stagingURL(for: groupID))
            throw CancellationError()
        } catch {
            managed.delete(managed.stagingURL(for: groupID))
            throw FileReferenceError.storageFailed
        }
        var files: [FileReferenceMetadata] = []
        do {
            for (index, occurrence) in occurrences.enumerated() {
                try Task.checkCancellation()
                let name = displayName(for: occurrence.url)
                let relativeInGroup = "\(index)/\(name)"
                let destination = staging.appendingPathComponent(relativeInGroup)
                try managed.copyItem(at: occurrence.url, to: destination)
                try Task.checkCancellation()
                let bytes = try managed.byteCount(at: destination)
                try Task.checkCancellation()
                files.append(
                    FileReferenceMetadata(
                        itemIndex: occurrence.itemIndex,
                        representationIndex: occurrence.representationIndex,
                        elementIndex: occurrence.elementIndex,
                        displayName: name,
                        originalPath: occurrence.url.path,
                        kind: .managedCopy(
                            relativePath: "\(groupID.uuidString)/\(relativeInGroup)"
                        ),
                        managedByteCount: bytes
                    )
                )
            }
        } catch is CancellationError {
            managed.delete(staging)
            throw CancellationError()
        } catch {
            managed.delete(staging)
            throw FileReferenceError.storageFailed
        }
        return StagedFileCapture(
            metadata: LocalRegisterMetadata(storageMode: .storeCopies, files: files),
            managedGroup: StagedManagedFileGroup(
                groupID: groupID,
                stagingURL: staging,
                finalURL: managed.groupURL(for: groupID)
            )
        )
    }
}

/// Off-main missing-reference check used by the background Register loader.
nonisolated protocol MissingReferenceChecking: Sendable {
    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference]
}
