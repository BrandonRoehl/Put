import Foundation

/// File capture, health, relink, and restore service seam.
protocol FileReferenceServicing: AnyObject {
    func prepareCapture(
        snapshot: PasteboardSnapshot,
        mode: FileStorageMode,
        groupID: UUID
    ) throws -> PreparedFileCapture
    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference]
    func resolvedSnapshot(for register: RegisterSnapshot) -> PasteboardSnapshot?
    @discardableResult
    func relink(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL,
        in store: any PutStore
    ) throws -> RegisterSnapshot
}

/// Prepared file metadata plus transactional managed-copy cleanup.
final class PreparedFileCapture {
    let metadata: LocalRegisterMetadata?
    private let commitAction: () throws -> Void
    private let stagingCleanup: () -> Void
    private let committedCleanup: () -> Void
    private var isCommitted = false

    init(
        metadata: LocalRegisterMetadata?,
        commitAction: @escaping () throws -> Void = {},
        stagingCleanup: @escaping () -> Void = {},
        committedCleanup: @escaping () -> Void = {}
    ) {
        self.metadata = metadata
        self.commitAction = commitAction
        self.stagingCleanup = stagingCleanup
        self.committedCleanup = committedCleanup
    }

    func commit() throws {
        guard !isCommitted else { return }
        try commitAction()
        isCommitted = true
    }

    func rollback() {
        if isCommitted {
            committedCleanup()
        } else {
            stagingCleanup()
        }
    }

    func cleanupAfterFailedSave() {
        rollback()
    }
}

/// Stores file references or managed copies and resolves them for restore.
final class LocalFileReferenceService: FileReferenceServicing, MissingReferenceChecking, @unchecked Sendable {
    nonisolated let bookmarks: any BookmarkProviding
    nonisolated let managed: ManagedFileStore
    nonisolated(unsafe) let fileManager: FileManager

    init(
        bookmarks: any BookmarkProviding,
        managed: ManagedFileStore,
        fileManager: FileManager = .default
    ) {
        self.bookmarks = bookmarks
        self.managed = managed
        self.fileManager = fileManager
    }

    func prepareCapture(
        snapshot: PasteboardSnapshot,
        mode: FileStorageMode,
        groupID: UUID
    ) throws -> PreparedFileCapture {
        let occurrences = snapshot.fileOccurrences
        guard !occurrences.isEmpty else {
            return PreparedFileCapture(metadata: nil)
        }
        switch mode {
        case .reference:
            return try prepareReferences(occurrences)
        case .storeCopies:
            return try prepareManagedCopies(occurrences, groupID: groupID)
        }
    }

    func displayName(for url: URL) -> String {
        let name = url.lastPathComponent
        return name.isEmpty || name == "/" ? "File" : name
    }
}

private extension LocalFileReferenceService {
    func prepareReferences(
        _ occurrences: [PasteboardFileOccurrence]
    ) throws -> PreparedFileCapture {
        var files: [FileReferenceMetadata] = []
        for occurrence in occurrences {
            let bookmark: Data
            do {
                bookmark = try bookmarks.createBookmark(for: occurrence.url)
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
        return PreparedFileCapture(
            metadata: LocalRegisterMetadata(storageMode: .reference, files: files)
        )
    }

    func prepareManagedCopies(
        _ occurrences: [PasteboardFileOccurrence],
        groupID: UUID
    ) throws -> PreparedFileCapture {
        let staging: URL
        do {
            staging = try managed.makeStagingDirectory(groupID: groupID)
        } catch {
            throw FileReferenceError.storageFailed
        }
        var files: [FileReferenceMetadata] = []
        do {
            for (index, occurrence) in occurrences.enumerated() {
                let name = displayName(for: occurrence.url)
                let relativeInGroup = "\(index)/\(name)"
                let destination = staging.appendingPathComponent(relativeInGroup)
                try managed.copyItem(at: occurrence.url, to: destination)
                let bytes = managed.byteCount(at: destination)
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
        } catch {
            managed.delete(staging)
            throw FileReferenceError.storageFailed
        }
        let managedStore = managed
        let finalGroupURL = managedStore.groupURL(for: groupID)
        return PreparedFileCapture(
            metadata: LocalRegisterMetadata(storageMode: .storeCopies, files: files),
            commitAction: {
                try managedStore.commit(staging: staging, groupID: groupID)
            },
            stagingCleanup: {
                managedStore.delete(staging)
            },
            committedCleanup: {
                managedStore.delete(finalGroupURL)
            }
        )
    }
}

/// Off-main missing-reference check used by the background Register loader.
nonisolated protocol MissingReferenceChecking: Sendable {
    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference]
}
