import Foundation

/// Context-menu actions offered for a RegisterBin tab.
///
/// An inaccessible RegisterBin offers only Unlock RegisterBin…, never Rename,
/// Change Color, Lock, or Delete. Accessible custom RegisterBins offer the normal
/// management actions plus Lock RegisterBin.
struct RegisterBinTabMenuConfiguration: Equatable, Sendable {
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
    func tabMenuConfiguration(for board: RegisterBinSnapshot) -> RegisterBinTabMenuConfiguration {
        if board.isClipboardHistory {
            return RegisterBinTabMenuConfiguration(
                offersRename: isRegisterBinAccessible(board.id)
            )
        }
        guard board.isCustom else { return RegisterBinTabMenuConfiguration() }
        if isRegisterBinAccessible(board.id) {
            return RegisterBinTabMenuConfiguration(
                offersRename: true,
                offersChangeColor: true,
                offersLock: true,
                offersDelete: true,
                isLockEnabled: canLockRegisterBin(id: board.id),
                unavailableReason: registerBinUnlockUnavailableReason
            )
        }
        return RegisterBinTabMenuConfiguration(
            offersUnlock: true,
            isUnlockEnabled: isRegisterBinAuthenticationAvailable,
            unavailableReason: registerBinUnlockUnavailableReason
        )
    }
}
