import Foundation

/// Immutable input to off-MainActor file-capture preparation.
nonisolated struct FileCapturePreparationInput: Equatable, Sendable {
    let snapshot: PasteboardSnapshot
    let mode: FileStorageMode
    let groupID: UUID

    init(snapshot: PasteboardSnapshot, mode: FileStorageMode, groupID: UUID) {
        self.snapshot = snapshot
        self.mode = mode
        self.groupID = groupID
    }
}

/// One managed-copy group staged for a single capture transaction.
nonisolated struct StagedManagedFileGroup: Equatable, Sendable {
    let groupID: UUID
    let stagingURL: URL
    let finalURL: URL

    init(groupID: UUID, stagingURL: URL, finalURL: URL) {
        self.groupID = groupID
        self.stagingURL = stagingURL
        self.finalURL = finalURL
    }
}

/// Immutable files staged off MainActor and not yet finalized for canonical admission.
nonisolated struct StagedFileCapture: Equatable, Sendable {
    let metadata: LocalRegisterMetadata?
    let managedGroup: StagedManagedFileGroup?

    init(metadata: LocalRegisterMetadata?, managedGroup: StagedManagedFileGroup? = nil) {
        self.metadata = metadata
        self.managedGroup = managedGroup
    }
}

/// Immutable input to off-MainActor relink preparation for one missing reference.
nonisolated struct FileRelinkPreparationInput: Equatable, Sendable {
    let register: RegisterSnapshot
    let referenceIndex: Int
    let replacementURL: URL
    let groupID: UUID

    init(
        register: RegisterSnapshot,
        referenceIndex: Int,
        replacementURL: URL,
        groupID: UUID
    ) {
        self.register = register
        self.referenceIndex = referenceIndex
        self.replacementURL = replacementURL
        self.groupID = groupID
    }
}

/// One managed-copy group moved into its final location by this capture transaction.
nonisolated struct FinalizedManagedFileGroup: Equatable, Sendable {
    let groupID: UUID
    let finalURL: URL

    init(groupID: UUID, finalURL: URL) {
        self.groupID = groupID
        self.finalURL = finalURL
    }
}

/// Immutable files finalized for canonical admission. Only these files may be cleaned
/// after a failed save; pre-existing managed groups are never represented here.
nonisolated struct FinalizedFileCapture: Equatable, Sendable {
    let metadata: LocalRegisterMetadata?
    let managedGroup: FinalizedManagedFileGroup?

    init(metadata: LocalRegisterMetadata?, managedGroup: FinalizedManagedFileGroup? = nil) {
        self.metadata = metadata
        self.managedGroup = managedGroup
    }
}

/// Sendable off-MainActor seam for bookmark creation, managed-file staging, recursive
/// byte accounting, and staged-copy finalization. MainActor owns the returned immutable
/// transaction values and decides when to finalize or clean them up.
nonisolated protocol FileCapturePreparing: Sendable {
    @concurrent
    func prepare(_ input: FileCapturePreparationInput) async throws -> StagedFileCapture

    @concurrent
    func finalize(_ staged: StagedFileCapture) async throws -> FinalizedFileCapture

    @concurrent
    func discardStaged(_ staged: StagedFileCapture) async

    @concurrent
    func discardFinalized(_ finalized: FinalizedFileCapture) async
}

/// Relink preparation uses the same staged-file transaction types and finalize/discard
/// ownership as capture so relinking cannot create a second file-staging abstraction.
nonisolated protocol FileRelinkPreparing: FileCapturePreparing {
    @concurrent
    func prepareRelink(
        _ input: FileRelinkPreparationInput
    ) async throws -> StagedFileCapture
}
