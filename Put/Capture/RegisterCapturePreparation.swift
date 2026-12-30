import Foundation

/// Immutable input to pure Register capture preparation.
nonisolated struct RegisterCapturePreparationInput: Equatable, Sendable {
    let snapshot: PasteboardSnapshot

    init(snapshot: PasteboardSnapshot) {
        self.snapshot = snapshot
    }
}

/// Immutable prepared values ready for MainActor admission.
nonisolated struct PreparedRegisterCapture: Equatable, Sendable {
    let snapshot: PasteboardSnapshot
    let kind: RegisterKind
    let plainText: String?
    let snapshotPayload: Data

    init(
        snapshot: PasteboardSnapshot,
        kind: RegisterKind,
        plainText: String?,
        snapshotPayload: Data
    ) {
        self.snapshot = snapshot
        self.kind = kind
        self.plainText = plainText
        self.snapshotPayload = snapshotPayload
    }
}

nonisolated enum RegisterCapturePreparationOutcome: Equatable, Sendable {
    case prepared(PreparedRegisterCapture)
    case unsupported
    case storageFailed
}

/// Pure preparation seam that runs off MainActor on immutable snapshot values.
nonisolated protocol RegisterCapturePreparing: Sendable {
    @concurrent
    func prepare(
        _ input: RegisterCapturePreparationInput
    ) async -> RegisterCapturePreparationOutcome
}

/// Default preparation: rich-text enrichment, classification, plain projection,
/// and JSON encoding without touching AppKit pasteboard or canonical storage.
nonisolated struct RegisterCapturePreparer: RegisterCapturePreparing {
    @concurrent
    func prepare(
        _ input: RegisterCapturePreparationInput
    ) async -> RegisterCapturePreparationOutcome {
        guard !Task.isCancelled else { return .storageFailed }
        let snapshot = input.snapshot.enrichingRichText()
        guard !Task.isCancelled else { return .storageFailed }
        guard let kind = snapshot.registerKind else {
            return .unsupported
        }
        let plainText = snapshot.plainTextProjection
        guard !Task.isCancelled else { return .storageFailed }
        guard let snapshotPayload = try? JSONEncoder().encode(snapshot) else {
            return .storageFailed
        }
        guard !Task.isCancelled else { return .storageFailed }
        return .prepared(
            PreparedRegisterCapture(
                snapshot: snapshot,
                kind: kind,
                plainText: plainText,
                snapshotPayload: snapshotPayload
            )
        )
    }
}
