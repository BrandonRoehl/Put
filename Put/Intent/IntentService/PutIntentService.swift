import Foundation

/// Access and mutations stay on MainActor. Search reads committed values
/// off actor and validates the accessible scope again after suspension.
@MainActor
final class PutIntentService {
    nonisolated static let defaultSearchLimit = 10
    nonisolated static let maximumSearchLimit = 50

    let store: any PutStore
    let access: any RegisterBinAccessProviding
    let now: () -> Date
    /// Called after a successful intent mutation so shared app refresh hooks run.
    var onStoreMutated: (() -> Void)?

    init(
        store: any PutStore,
        access: any RegisterBinAccessProviding = LockedRegisterBinAccessProvider(),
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

    /// Accessible RegisterBins in RegisterBin order.
    func accessibleRegisterBins() throws -> [RegisterBinSnapshot] {
        do {
            return try access.accessibleRegisterBins(in: store)
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Resolves one accessible RegisterBin, distinguishing missing from locked.
    func accessibleRegisterBin(id: UUID) throws -> RegisterBinSnapshot {
        do {
            guard let board = try store.registerBin(id: id) else {
                throw PutIntentError.registerBinNotFound(id)
            }
            guard try access.isRegisterBinAccessible(id, in: store) else {
                throw PutIntentError.registerBinInaccessible(id)
            }
            return board
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Resolves an accessible Register by stable ID; locked RegisterBins are excluded.
    func accessibleRegister(id: UUID) throws -> RegisterSnapshot? {
        do {
            guard let register = try store.register(id: id) else { return nil }
            guard let ownerID = register.registerBinID,
                try access.isRegisterBinAccessible(ownerID, in: store)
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

    /// Newest accessible Register, optionally filtered by kind and RegisterBin.
    ///
    /// Highest `entryTime` wins; deterministic ties break by RegisterBin order and
    /// then `id.uuidString` ascending. A requested RegisterBin is validated first so a
    /// missing or locked RegisterBin surfaces an error instead of falling back.
    func latestRegister(
        kind: RegisterKind? = nil,
        registerBinID: UUID? = nil
    ) async throws -> RegisterSnapshot? {
        let boards: [RegisterBinSnapshot]
        if let registerBinID {
            boards = [try accessibleRegisterBin(id: registerBinID)]
        } else {
            boards = try accessibleRegisterBins()
        }
        guard !boards.isEmpty else { return nil }

        let matches = try await accessibleMatches(
            boards: boards,
            kind: kind,
            limit: 1
        )
        return matches.first
    }

    /// Moves an accessible Register to an accessible RegisterBin using the canonical
    /// store move operation: entry time refreshes, capture time is preserved,
    /// Clipboard History capacity is enforced, and moving to the same RegisterBin is
    /// idempotent success. Refresh hooks run only after a successful move.
    @discardableResult
    func moveRegister(
        id: UUID,
        toRegisterBin destinationID: UUID,
        at date: Date
    ) throws -> RegisterSnapshot {
        guard let register = try accessibleRegister(id: id) else {
            throw PutIntentError.registerNotFound(id)
        }
        _ = try accessibleRegisterBin(id: destinationID)
        let moved: RegisterSnapshot?
        do {
            moved = try store.moveRegister(
                id: register.id,
                toRegisterBin: destinationID,
                at: date
            )
        } catch let error as PutIntentError {
            throw error
        } catch let error as PutStoreError {
            switch error {
            case .registerNotFound(let missingID):
                throw PutIntentError.registerNotFound(missingID)
            case .registerBinNotFound(let missingID):
                throw PutIntentError.registerBinNotFound(missingID)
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
        let boards = try accessibleRegisterBins()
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
    /// then RegisterBin order, then stable ID ascending. A requested RegisterBin is
    /// validated first so missing or locked RegisterBins surface a clear error instead
    /// of silently falling back. The limit defaults to 10 and is bounded to 0...50.
    func searchRegisters(
        query: String,
        kind: RegisterKind? = nil,
        registerBinID: UUID? = nil,
        limit: Int = PutIntentService.defaultSearchLimit
    ) async throws -> [RegisterSnapshot] {
        let boards: [RegisterBinSnapshot]
        if let registerBinID {
            boards = [try accessibleRegisterBin(id: registerBinID)]
        } else {
            boards = try accessibleRegisterBins()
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
    /// Blank or whitespace-only text is rejected. The target RegisterBin defaults to
    /// Clipboard History; Clipboard History capacity eviction applies on save.
    func createTextRegister(
        text: String,
        registerBinID: UUID? = nil
    ) throws -> RegisterSnapshot {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw PutIntentError.blankText
        }
        let target = try createTargetRegisterBin(id: registerBinID)
        let snapshot = PasteboardSnapshot.plainText(text)
        return try createRegister(
            kind: .text,
            text: text,
            snapshot: snapshot,
            registerBin: target
        )
    }

    /// Creates a sync-eligible Link Register from an absolute URL with a scheme.
    func createLinkRegister(
        url: URL,
        registerBinID: UUID? = nil
    ) throws -> RegisterSnapshot {
        try createLinkRegister(urlString: url.absoluteString, registerBinID: registerBinID)
    }

    /// Creates a sync-eligible Link Register from URL text after strict validation.
    ///
    /// Blank, relative, file, and malformed/unsupported URLs are rejected. The
    /// target RegisterBin defaults to Clipboard History.
    func createLinkRegister(
        urlString: String,
        registerBinID: UUID? = nil
    ) throws -> RegisterSnapshot {
        let validatedURLString = try Self.validatedLinkURLString(urlString)
        let target = try createTargetRegisterBin(id: registerBinID)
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
            registerBin: target
        )
    }

    private func createTargetRegisterBin(id: UUID?) throws -> RegisterBinSnapshot {
        try accessibleRegisterBin(id: id ?? RegisterBinIdentifiers.clipboardHistory)
    }

    private func createRegister(
        kind: RegisterKind,
        text: String,
        snapshot: PasteboardSnapshot,
        registerBin: RegisterBinSnapshot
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
            registerBinID: registerBin.id,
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
        boards: [RegisterBinSnapshot],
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
        let accessible = request.boardIDs.intersection(try accessibleRegisterBins().map(\.id))
        return registers.filter { register in
            guard let owner = register.registerBinID else { return false }
            return accessible.contains(owner)
        }
    }
}
