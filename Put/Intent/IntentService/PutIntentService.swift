import Foundation

/// Business behavior shared by App Intents and entities. Runs synchronously on
/// MainActor so the canonical `PutStore` and its context retain single ownership;
/// App Intents' async protocol methods hop here explicitly. No unstructured tasks
/// or background contexts are introduced.
@MainActor
final class PutIntentService {
    let store: any PutStore
    let access: any PutboardAccessProviding
    /// Called after a successful intent mutation so shared app refresh hooks run.
    var onStoreMutated: (() -> Void)?

    init(
        store: any PutStore,
        access: any PutboardAccessProviding = UnrestrictedPutboardAccess()
    ) {
        self.store = store
        self.access = access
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
    ) throws -> RegisterSnapshot? {
        let boards: [PutboardSnapshot]
        if let putboardID {
            boards = [try accessiblePutboard(id: putboardID)]
        } else {
            boards = try accessiblePutboards()
        }
        guard !boards.isEmpty else { return nil }

        let matches = try accessibleMatches(
            boards: boards,
            kind: kind,
            putboardID: putboardID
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
    func matchingRegisters(matching query: String) throws -> [RegisterSnapshot] {
        let boards = try accessiblePutboards()
        guard !boards.isEmpty else { return [] }
        return try accessibleMatches(
            boards: boards,
            kind: nil,
            putboardID: nil,
            matching: query
        )
    }

    private func accessibleMatches(
        boards: [PutboardSnapshot],
        kind: RegisterKind?,
        putboardID: UUID?,
        matching query: String? = nil
    ) throws -> [RegisterSnapshot] {
        let boardRank = Dictionary(
            uniqueKeysWithValues: boards.enumerated().map { ($0.element.id, $0.offset) }
        )
        let registers: [RegisterSnapshot]
        do {
            registers = try store.registers()
        } catch let error as PutIntentError {
            throw error
        } catch {
            throw PutIntentError.storageFailure
        }
        let filtered = registers.filter { register in
            guard let ownerID = register.putboardID,
                boardRank[ownerID] != nil,
                putboardID == nil || ownerID == putboardID,
                kind == nil || register.kind == kind
            else {
                return false
            }
            guard let query else { return true }
            return register.matchesSearch(query)
        }
        return filtered.sorted { lhs, rhs in
            let lhsEntry = lhs.entryTime ?? .distantPast
            let rhsEntry = rhs.entryTime ?? .distantPast
            if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
            let lhsRank = lhs.putboardID.flatMap { boardRank[$0] } ?? Int.max
            let rhsRank = rhs.putboardID.flatMap { boardRank[$0] } ?? Int.max
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }
}
