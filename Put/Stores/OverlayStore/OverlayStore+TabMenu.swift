import Foundation

/// Context-menu actions offered for a Putboard tab.
///
/// An inaccessible Putboard offers only Unlock Putboard…, never Rename,
/// Change Color, Lock, or Delete. Accessible custom Putboards offer the normal
/// management actions plus Lock Putboard.
struct PutboardTabMenuConfiguration: Equatable, Sendable {
    var offersRename = false
    var offersChangeColor = false
    var offersLock = false
    var offersUnlock = false
    var offersDelete = false
    var isLockEnabled = false
    var isUnlockEnabled = false
    var unavailableReason: String?
}

extension OverlayStore {
    func tabMenuConfiguration(for board: PutboardSnapshot) -> PutboardTabMenuConfiguration {
        guard board.isCustom else { return PutboardTabMenuConfiguration() }
        if isPutboardAccessible(board.id) {
            return PutboardTabMenuConfiguration(
                offersRename: true,
                offersChangeColor: true,
                offersLock: true,
                offersDelete: true,
                isLockEnabled: canLockPutboard(id: board.id),
                unavailableReason: putboardUnlockUnavailableReason
            )
        }
        return PutboardTabMenuConfiguration(
            offersUnlock: true,
            isUnlockEnabled: isPutboardAuthenticationAvailable,
            unavailableReason: putboardUnlockUnavailableReason
        )
    }
}
