import Foundation

/// Reason a Putboard-scoped operation was refused by the overlay access layer.
enum PutboardAccessError: Error, Equatable {
    case inaccessiblePutboard(UUID)

    var message: String {
        switch self {
        case .inaccessiblePutboard:
            return "Unlock the Putboard first."
        }
    }
}

/// Shared accessible-Putboard seam consumed by App Intents, entities, and future
/// cross-Putboard surfaces.
///
/// Lock storage and session unlock policy live behind this seam. App Intents and
/// entity queries never read lock settings directly; a locked Putboard is simply
/// absent from `accessiblePutboards(in:)` and returns false from
/// `isPutboardAccessible(_:in:)`. Shortcuts and Siri have no overlay unlock
/// session, so a locked Putboard remains inaccessible there.
protocol PutboardAccessProviding {
    /// Accessible Putboards in Putboard order.
    func accessiblePutboards(in store: any PutStore) throws -> [PutboardSnapshot]
    /// Whether the Putboard exists and is accessible to the caller.
    func isPutboardAccessible(_ id: UUID, in store: any PutStore) throws -> Bool
}

/// Default seam implementation for stores without a locked-Putboard feature.
/// Every existing Putboard is accessible.
struct UnrestrictedPutboardAccess: PutboardAccessProviding {
    func accessiblePutboards(in store: any PutStore) throws -> [PutboardSnapshot] {
        try store.putboards()
    }

    func isPutboardAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        try store.putboard(id: id) != nil
    }
}

/// Production accessible-Putboard seam for surfaces without an overlay unlock
/// session (MCP, App Intents, entity queries). Lock storage is read only here;
/// consumers never inspect device-local lock settings directly. Clipboard
/// History is always accessible and can never be locked.
struct LockedPutboardAccessProvider: PutboardAccessProviding {
    func accessiblePutboards(in store: any PutStore) throws -> [PutboardSnapshot] {
        let lockedIDs = try store.lockedPutboardIDs()
        return try store.putboards().filter { board in
            board.isClipboardHistory || !lockedIDs.contains(board.id)
        }
    }

    func isPutboardAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        guard let board = try store.putboard(id: id) else { return false }
        guard !board.isClipboardHistory else { return true }
        return try !store.lockedPutboardIDs().contains(id)
    }
}
