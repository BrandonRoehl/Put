import Foundation

/// Access and mutations stay on MainActor. Search reads committed values
/// off actor and validates the accessible scope again after suspension.
@MainActor
final class PutIntentService {
    nonisolated static let defaultSearchLimit = 10
    nonisolated static let maximumSearchLimit = 50

    let store: any PutStore
    let access: any PutboardAccessProviding
    let now: () -> Date
    /// Called after a successful intent mutation so shared app refresh hooks run.
    var onStoreMutated: (() -> Void)?

    init(
        store: any PutStore,
        access: any PutboardAccessProviding = LockedPutboardAccessProvider(),
        now: @escaping () -> Date = { Date() }
    ) {
        self.store = store
        self.access = access
        self.now = now
    }

    /// Runs shared refresh hooks after a successful intent mutation.
    func notifyStoreMutated() {
        onStoreMutated?()
    }

    /// Accessible Putboards in Putboard order.
    func accessiblePutboards() throws -> [PutboardSnapshot] {
        do {
            return try access.accessiblePutboards(in: store)
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Resolves one accessible Putboard, distinguishing missing from locked.
    func accessiblePutboard(id: UUID) throws -> PutboardSnapshot {
        do {
            guard let board = try store.putboard(id: id) else {
                throw PutIntentError.putboardNotFound(id)
            }
            guard try access.isPutboardAccessible(id, in: store) else {
                throw PutIntentError.putboardInaccessible(id)
            }
            return board
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Resolves an accessible Register by stable ID; locked Putboards are excluded.
    func accessibleRegister(id: UUID) throws -> RegisterSnapshot? {
        do {
            guard let register = try store.register(id: id) else { return nil }
            guard let ownerID = register.putboardID,
                try access.isPutboardAccessible(ownerID, in: store)
            else {
                return nil
            }
            return register
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Newest accessible Register, optionally filtered by kind and Putboard.
    ///
    /// Highest `entryTime` wins; deterministic ties break by Putboard order and
    /// then `id.uuidString` ascending. A requested Putboard is validated first so a
    /// missing or locked Putboard surfaces an error instead of falling back.
    func latestRegister(
        kind: RegisterKind? = nil,
        putboardID: UUID? = nil
    ) async throws -> RegisterSnapshot? {
        let boards: [PutboardSnapshot]
        if let putboardID {
            boards = [try accessiblePutboard(id: putboardID)]
        } else {
            boards = try accessiblePutboards()
        }
        guard !boards.isEmpty else { return nil }

        let matches = try await accessibleMatches(
            boards: boards,
            kind: kind,
            limit: 1
        )
        return matches.first
    }

    /// Moves an accessible Register to an accessible Putboard using the canonical
    /// store move operation: entry time refreshes, capture time is preserved,
    /// Clipboard History capacity is enforced, and moving to the same Putboard is
    /// idempotent success. Refresh hooks run only after a successful move.
    @discardableResult
    func moveRegister(
        id: UUID,
        toPutboard destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot {
        guard let register = try accessibleRegister(id: id) else {
            throw PutIntentError.registerNotFound(id)
        }
        _ = try accessiblePutboard(id: destinationID)
        let moved: RegisterSnapshot?
        do {
            moved = try store.moveRegister(
                id: register.id,
                toPutboard: destinationID,
                at: date
            )
        } catch let error as PutIntentError {
            throw error
        } catch let error as PutStoreError {
            switch error {
            case .registerNotFound(let missingID):
                throw PutIntentError.registerNotFound(missingID)
            case .putboardNotFound(let missingID):
                throw PutIntentError.putboardNotFound(missingID)
            case .invalidHistoryCapacity:
                throw PutIntentError.storageFailure
            }
        } catch {
            throw PutIntentError.storageFailure
        }
        guard let moved else {
            throw PutIntentError.registerNotFound(id)
        }
        notifyStoreMutated()
        return moved
    }

    /// Accessible Registers matching the existing case- and diacritic-insensitive
    /// search semantics, in the same deterministic newest-first order as `latestRegister`.
    func matchingRegisters(matching query: String) async throws -> [RegisterSnapshot] {
        let boards = try accessiblePutboards()
        guard !boards.isEmpty else { return [] }
        return try await accessibleMatches(
            boards: boards,
            kind: nil,
            matching: query
        )
    }

    /// Searches accessible Registers with the existing searchable-text rules.
    ///
    /// Results keep the deterministic newest-entered order: entry time descending,
    /// then Putboard order, then stable ID ascending. A requested Putboard is
    /// validated first so missing or locked Putboards surface a clear error instead
    /// of silently falling back. The limit defaults to 10 and is bounded to 0...50.
    func searchRegisters(
        query: String,
        kind: RegisterKind? = nil,
        putboardID: UUID? = nil,
        limit: Int = PutIntentService.defaultSearchLimit
    ) async throws -> [RegisterSnapshot] {
        let boards: [PutboardSnapshot]
        if let putboardID {
            boards = [try accessiblePutboard(id: putboardID)]
        } else {
            boards = try accessiblePutboards()
        }
        let boundedLimit = min(max(limit, 0), Self.maximumSearchLimit)
        guard !boards.isEmpty, boundedLimit > 0 else { return [] }
        let matches = try await accessibleMatches(
            boards: boards,
            kind: kind,
            matching: query,
            limit: boundedLimit
        )
        return matches
    }

    /// Creates a sync-eligible Text Register through canonical admission.
    ///
    /// Blank or whitespace-only text is rejected. The target Putboard defaults to
    /// Clipboard History; Clipboard History capacity eviction applies on save.
    func createTextRegister(
        text: String,
        putboardID: UUID? = nil
    ) throws -> RegisterSnapshot {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PutIntentError.blankText
        }
        let target = try createTargetPutboard(id: putboardID)
        let snapshot = PasteboardSnapshot.plainText(text)
        return try createRegister(
            kind: .text,
            text: text,
            snapshot: snapshot,
            putboard: target
        )
    }

    /// Creates a sync-eligible Link Register from an absolute URL with a scheme.
    func createLinkRegister(
        url: URL,
        putboardID: UUID? = nil
    ) throws -> RegisterSnapshot {
        try createLinkRegister(urlString: url.absoluteString, putboardID: putboardID)
    }

    /// Creates a sync-eligible Link Register from URL text after strict validation.
    ///
    /// Blank, relative, file, and malformed/unsupported URLs are rejected. The
    /// target Putboard defaults to Clipboard History.
    func createLinkRegister(
        urlString: String,
        putboardID: UUID? = nil
    ) throws -> RegisterSnapshot {
        let validatedURLString = try Self.validatedLinkURLString(urlString)
        let target = try createTargetPutboard(id: putboardID)
        let snapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.url,
                            data: Data(validatedURLString.utf8)
                        )
                    ]
                )
            ]
        )
        return try createRegister(
            kind: .link,
            text: validatedURLString,
            snapshot: snapshot,
            putboard: target
        )
    }

    private func createTargetPutboard(id: UUID?) throws -> PutboardSnapshot {
        try accessiblePutboard(id: id ?? PutboardIdentifiers.clipboardHistory)
    }

    private func createRegister(
        kind: RegisterKind,
        text: String,
        snapshot: PasteboardSnapshot,
        putboard: PutboardSnapshot
    ) throws -> RegisterSnapshot {
        let snapshotPayload: Data
        do {
            snapshotPayload = try JSONEncoder().encode(snapshot)
        } catch {
            throw PutIntentError.storageFailure
        }
        let timestamp = now()
        let register = RegisterSnapshot(
            id: UUID(),
            putboardID: putboard.id,
            kind: kind,
            text: text,
            snapshotPayload: snapshotPayload,
            isSyncEligible: kind.supportsSync,
            captureTime: timestamp,
            entryTime: timestamp,
            updatedAt: timestamp
        )
        do {
            try store.saveRegister(register)
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
        notifyStoreMutated()
        return register
    }

    private static func validatedLinkURLString(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PutIntentError.blankURL }
        guard let url = URL(string: trimmed), let scheme = url.scheme, !scheme.isEmpty else {
            let decoded = trimmed.removingPercentEncoding ?? trimmed
            if decoded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw PutIntentError.blankURL
            }
            throw PutIntentError.relativeURL
        }
        guard !url.isFileURL, scheme.lowercased() != "file" else {
            throw PutIntentError.fileURLNotAllowed
        }
        guard RegisterKindClassifier.isSingleAbsoluteURL(trimmed) else {
            throw PutIntentError.invalidURL
        }
        return url.absoluteString
    }

    private func accessibleMatches(
        boards: [PutboardSnapshot],
        kind: RegisterKind?,
        matching query: String = "",
        limit: Int = .max
    ) async throws -> [RegisterSnapshot] {
        let request = RegisterSearchRequest(
            scope: .ordered(boards.map(\.id)), query: query, kind: kind, limit: limit
        )
        let registers: [RegisterSnapshot]
        do {
            registers = try await store.registerMatches(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
        try Task.checkCancellation()
        let accessible = request.boardIDs.intersection(try accessiblePutboards().map(\.id))
        return registers.filter { register in
            guard let owner = register.putboardID else { return false }
            return accessible.contains(owner)
        }
    }
}
