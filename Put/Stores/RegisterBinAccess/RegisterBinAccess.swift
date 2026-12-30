import Foundation

/// Reason a RegisterBin-scoped operation was refused by the overlay access layer.
enum RegisterBinAccessError: Error, Equatable {
    case inaccessibleRegisterBin(UUID)

    var message: String {
        switch self {
        case .inaccessibleRegisterBin:
            return "Unlock the Bin first."
        }
    }
}

/// Shared accessible-RegisterBin seam consumed by App Intents, entities, and future
/// cross-RegisterBin surfaces.
///
/// Lock storage and session unlock policy live behind this seam. App Intents and
/// entity queries never read lock settings directly; a locked RegisterBin is simply
/// absent from `accessibleRegisterBins(in:)` and returns false from
/// `isRegisterBinAccessible(_:in:)`. Shortcuts and Siri have no overlay unlock
/// session, so a locked RegisterBin remains inaccessible there.
protocol RegisterBinAccessProviding {
    /// Accessible RegisterBins in RegisterBin order.
    func accessibleRegisterBins(in store: any PutStore) throws -> [RegisterBinSnapshot]
    /// Whether the RegisterBin exists and is accessible to the caller.
    func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws -> Bool
}

/// Default seam implementation for stores without a locked-RegisterBin feature.
/// Every existing RegisterBin is accessible.
struct UnrestrictedRegisterBinAccess: RegisterBinAccessProviding {
    func accessibleRegisterBins(in store: any PutStore) throws -> [RegisterBinSnapshot] {
        try store.registerBins()
    }

    func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        try store.registerBin(id: id) != nil
    }
}

/// Production accessible-RegisterBin seam for surfaces without an overlay unlock
/// session (MCP, App Intents, entity queries). Lock storage is read only here;
/// consumers never inspect device-local lock settings directly. Clipboard
/// History is always accessible and can never be locked.
struct LockedRegisterBinAccessProvider: RegisterBinAccessProviding {
    func accessibleRegisterBins(in store: any PutStore) throws -> [RegisterBinSnapshot] {
        let lockedIDs = try store.lockedRegisterBinIDs()
        return try store.registerBins().filter { board in
            board.isClipboardHistory || !lockedIDs.contains(board.id)
        }
    }

    func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        guard let board = try store.registerBin(id: id) else { return false }
        guard !board.isClipboardHistory else { return true }
        return try !store.lockedRegisterBinIDs().contains(id)
    }
}
