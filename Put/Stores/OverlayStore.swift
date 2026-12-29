import AppKit
import Foundation
import Observation

/// Presentation and selection state for the Putboard overlay.
@MainActor
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var registers: [RegisterSnapshot] = []
    private(set) var selectedRegisterID: UUID?
    var plainTextModifier: PlainTextModifier = .shift
    private(set) var isPlainTextModifierHeld = false

    @ObservationIgnored
    private let store: (any PutStore)?

    @ObservationIgnored
    var onCommit: ((RegisterSnapshot) -> Void)?

    init(
        store: (any PutStore)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil
    ) {
        self.store = store
        self.onCommit = onCommit
    }

    var selectedRegister: RegisterSnapshot? {
        guard let selectedRegisterID else { return nil }
        return registers.first { $0.id == selectedRegisterID }
    }

    func markPresented() {
        isPresented = true
        loadRegisters()
        selectedRegisterID = registers.first?.id
    }

    func markDismissed() {
        isPresented = false
        selectedRegisterID = nil
        isPlainTextModifierHeld = false
    }

    func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
        isPlainTextModifierHeld = plainTextModifier.isHeld(in: flags)
    }

    /// Reloads Clipboard History while keeping selection when that Register still exists.
    func reloadRegisters() {
        loadRegisters()
        if let selectedRegisterID,
            registers.contains(where: { $0.id == selectedRegisterID })
        {
            return
        }
        selectedRegisterID = registers.first?.id
    }

    func selectPrevious() {
        moveSelection(by: -1)
    }

    func selectNext() {
        moveSelection(by: 1)
    }

    func moveSelection(by delta: Int) {
        guard !registers.isEmpty else {
            selectedRegisterID = nil
            return
        }
        let currentIndex =
            selectedRegisterID.flatMap { id in
                registers.firstIndex { $0.id == id }
            } ?? 0
        let targetIndex = min(max(currentIndex + delta, 0), registers.count - 1)
        selectedRegisterID = registers[targetIndex].id
    }

    func commitSelected() {
        guard let selectedRegister else { return }
        onCommit?(selectedRegister)
    }

    func commit(registerID: UUID) {
        guard let register = registers.first(where: { $0.id == registerID }) else { return }
        onCommit?(register)
    }

    private func loadRegisters() {
        guard let store else {
            registers = []
            return
        }
        registers = (try? store.clipboardHistoryRegisters()) ?? []
    }
}
