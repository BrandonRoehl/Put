import Carbon
import Foundation

/// Registration seam shared by production Carbon hotkeys and test fakes.
/// `register` replaces any existing registration for `id`; if the new binding fails,
/// the previous registration for `id` stays active. A successful replacement removes the old one.
@MainActor
protocol HotKeyRegistering: AnyObject {
    @discardableResult
    func register(
        binding: HotKeyBinding,
        id: UInt32,
        action: @escaping () -> Void
    ) -> Bool

    func unregister(id: UInt32)
}

extension GlobalHotKeyCenter: HotKeyRegistering {}

/// Registers Quick Paste digit hotkeys only while the Putboard overlay is open.
@MainActor
final class QuickPasteHotKeyManager {
    static let slotCount = 9
    private static let digitKeyCodes: [Int] = [
        kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3,
        kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6,
        kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]

    private let registrar: any HotKeyRegistering
    private let onQuickPaste: (Int) -> Void
    private(set) var registeredModifier: PlainTextModifier?
    private var registeredIDs: [UInt32] = []

    init(
        registrar: any HotKeyRegistering,
        onQuickPaste: @escaping (Int) -> Void
    ) {
        self.registrar = registrar
        self.onQuickPaste = onQuickPaste
    }

    static func binding(
        slot: Int,
        modifier: PlainTextModifier
    ) -> HotKeyBinding? {
        guard slot >= 1, slot <= slotCount else { return nil }
        return HotKeyBinding(
            keyCode: UInt32(digitKeyCodes[slot - 1]),
            modifiers: modifier.carbonModifierMask
        )
    }

    func update(isOpen: Bool, modifier: PlainTextModifier) {
        guard isOpen else {
            unregisterAll()
            return
        }
        if registeredModifier == modifier, !registeredIDs.isEmpty {
            return
        }
        unregisterAll()
        registeredModifier = modifier
        for slot in 1...Self.slotCount {
            guard let binding = Self.binding(slot: slot, modifier: modifier) else {
                continue
            }
            let id = GlobalHotKeyID.quickPaste(slot: slot)
            let registered = registrar.register(binding: binding, id: id) { [weak self] in
                self?.onQuickPaste(slot)
            }
            if registered {
                registeredIDs.append(id)
            }
        }
    }

    func overlayDidOpen(modifier: PlainTextModifier) {
        update(isOpen: true, modifier: modifier)
    }

    func overlayDidClose() {
        unregisterAll()
    }

    func modifierDidChange(to modifier: PlainTextModifier, isOpen: Bool) {
        update(isOpen: isOpen, modifier: modifier)
    }

    private func unregisterAll() {
        for id in registeredIDs {
            registrar.unregister(id: id)
        }
        registeredIDs.removeAll()
        registeredModifier = nil
    }
}
