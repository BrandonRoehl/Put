import AppKit
import Foundation
import Observation

/// Presentation, Putboard, and selection state for the Putboard overlay.
@MainActor
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var putboards: [PutboardSnapshot] = [.clipboardHistory()]
    private(set) var activePutboardID: UUID = PutboardIdentifiers.clipboardHistory
    private(set) var registers: [RegisterSnapshot] = []
    private(set) var selectedRegisterID: UUID?
    var plainTextModifier: PlainTextModifier = .shift
    private(set) var isPlainTextModifierHeld = false
    private(set) var missingReferencesByRegisterID: [UUID: [MissingFileReference]] = [:]
    private(set) var editingPutboardID: UUID?
    private(set) var searchResetToken = 0
    private(set) var scrollToStartToken = 0

    @ObservationIgnored
    let store: (any PutStore)?

    @ObservationIgnored
    let fileReferences: (any FileReferenceServicing)?

    @ObservationIgnored
    var onCommit: ((RegisterSnapshot) -> Void)?

    init(
        store: (any PutStore)? = nil,
        fileReferences: (any FileReferenceServicing)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil
    ) {
        self.store = store
        self.fileReferences = fileReferences
        self.onCommit = onCommit
    }

    var activePutboard: PutboardSnapshot {
        putboards.first { $0.id == activePutboardID } ?? .clipboardHistory()
    }

    var isEditingPutboardName: Bool {
        editingPutboardID != nil
    }

    var emptyState: PutboardEmptyState? {
        guard registers.isEmpty else { return nil }
        return activePutboard.isClipboardHistory ? .clipboardHistory : .customPutboard
    }

    func markPresented(preferClipboardHistory: Bool = false) {
        isPresented = true
        loadPutboards()
        if preferClipboardHistory {
            activePutboardID = PutboardIdentifiers.clipboardHistory
            persistLastViewedPutboard(activePutboardID)
        } else {
            restoreLastViewedPutboard()
        }
        loadRegisters()
        resetBoardPresentation()
    }

    func markDismissed() {
        isPresented = false
        selectedRegisterID = nil
        isPlainTextModifierHeld = false
        editingPutboardID = nil
        searchResetToken += 1
        scrollToStartToken += 1
    }

    func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
        isPlainTextModifierHeld = plainTextModifier.isHeld(in: flags)
    }

    /// Reloads the active Putboard while keeping selection when it still exists.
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

    // MARK: - Internal state updates for extensions

    func setPutboards(_ boards: [PutboardSnapshot]) {
        putboards = boards
    }

    func setActivePutboardID(_ id: UUID) {
        activePutboardID = id
    }

    func setEditingPutboardID(_ id: UUID?) {
        editingPutboardID = id
    }

    func setSelectedRegisterID(_ id: UUID?) {
        selectedRegisterID = id
    }

    func resetBoardPresentation() {
        searchResetToken += 1
        scrollToStartToken += 1
        selectedRegisterID = registers.first?.id
    }

    func selectNeighbor(around index: Int?) {
        guard !registers.isEmpty else {
            selectedRegisterID = nil
            return
        }
        let target = min(max(index ?? 0, 0), registers.count - 1)
        selectedRegisterID = registers[target].id
    }

    func loadRegisters() {
        guard let store else {
            registers = []
            missingReferencesByRegisterID = [:]
            return
        }
        registers = (try? store.registers(onPutboard: activePutboardID)) ?? []
        refreshMissingReferences()
    }

    private func refreshMissingReferences() {
        guard let fileReferences else {
            missingReferencesByRegisterID = [:]
            return
        }
        var missing: [UUID: [MissingFileReference]] = [:]
        for register in registers {
            let references = fileReferences.missingReferences(for: register)
            if !references.isEmpty {
                missing[register.id] = references
            }
        }
        missingReferencesByRegisterID = missing
    }
}
