import AppKit
import Foundation
import Observation

/// Presentation, Putboard, and selection state for the Putboard overlay.
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var putboards: [PutboardSnapshot] = [.clipboardHistory()]
    private(set) var activePutboardID: UUID = PutboardIdentifiers.clipboardHistory
    private(set) var registers: [RegisterSnapshot] = []
    private(set) var selectedRegisterID: UUID?
    var plainTextModifier: PlainTextModifier = .shift
    var quickPasteModifier: PlainTextModifier = .command
    var alwaysPastePlainText = false
    private(set) var isPlainTextModifierHeld = false
    private(set) var isQuickPasteModifierHeld = false
    private(set) var isSearchExpanded = false
    private(set) var isSearchFieldFocused = false
    private(set) var missingReferencesByRegisterID: [UUID: [MissingFileReference]] = [:]
    private(set) var editingPutboardID: UUID?
    private(set) var searchResetToken = 0
    private(set) var scrollToStartToken = 0
    private(set) var scrollToSelectionToken = 0
    private var searchQueryStorage = ""

    @ObservationIgnored
    let store: (any PutStore)?

    @ObservationIgnored
    let fileReferences: (any FileReferenceServicing)?

    @ObservationIgnored
    var onCommit: ((RegisterSnapshot) -> Void)?

    @ObservationIgnored
    var onStoreMutated: (() -> Void)?

    @ObservationIgnored
    var onNotice: ((ToastSpec) -> Void)?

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

    var searchQuery: String {
        get { searchQueryStorage }
        set { updateSearchQuery(newValue) }
    }

    /// Registers in the active Putboard matching the current query, in order.
    var visibleRegisters: [RegisterSnapshot] {
        let query = searchQueryStorage
        guard !query.isEmpty else { return registers }
        return registers.filter { $0.matchesSearch(query) }
    }

    var filteredRegisters: [RegisterSnapshot] {
        visibleRegisters
    }

    var isEditingPutboardName: Bool {
        editingPutboardID != nil
    }

    var activePlainTextGlyph: String? {
        isPlainTextModifierHeld ? plainTextModifier.displayGlyph : nil
    }

    var emptyState: PutboardEmptyState? {
        if !searchQueryStorage.isEmpty && visibleRegisters.isEmpty {
            return .noSearchResults
        }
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
        isSearchFieldFocused = false
        resetBoardPresentation()
    }

    func markDismissed() {
        isPresented = false
        selectedRegisterID = nil
        isPlainTextModifierHeld = false
        isQuickPasteModifierHeld = false
        isSearchExpanded = false
        isSearchFieldFocused = false
        searchQueryStorage = ""
        editingPutboardID = nil
        searchResetToken += 1
        scrollToStartToken += 1
    }

    func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
        let plainTextHeld = plainTextModifier.isHeld(in: flags)
        let quickPasteHeld = quickPasteModifier.isHeld(in: flags)
        if plainTextHeld != isPlainTextModifierHeld {
            isPlainTextModifierHeld = plainTextHeld
        }
        if quickPasteHeld != isQuickPasteModifierHeld {
            isQuickPasteModifierHeld = quickPasteHeld
        }
    }

    func toggleSearch() {
        if isSearchExpanded {
            collapseSearch()
        } else {
            expandSearch()
        }
    }

    func expandSearch() {
        isSearchExpanded = true
        isSearchFieldFocused = true
    }

    func collapseSearch() {
        isSearchExpanded = false
        isSearchFieldFocused = false
        searchQueryStorage = ""
        searchResetToken += 1
        scrollToSelectionToken += 1
    }

    func updateSearchQuery(_ newValue: String) {
        guard newValue != searchQueryStorage else { return }
        searchQueryStorage = newValue
    }

    func setSearchFieldFocused(_ focused: Bool) {
        isSearchFieldFocused = focused
    }

    /// Quick Paste badge for a 1-based visible slot, only while its modifier is held.
    func quickPasteBadge(for slot: Int) -> String? {
        guard isQuickPasteModifierHeld,
            slot >= 1,
            slot <= 9,
            slot <= visibleRegisters.count
        else {
            return nil
        }
        return "\(quickPasteModifier.displayGlyph)\(slot)"
    }

    /// Reloads the active Putboard while keeping selection when it still exists.
    func reloadRegisters() {
        let previousSelection = selectedRegisterID
        let previousIndex = previousSelection.flatMap { id in
            registers.firstIndex { $0.id == id }
        }
        loadRegisters()
        if let selectedRegisterID,
            registers.contains(where: { $0.id == selectedRegisterID })
        {
            return
        }
        if previousSelection != nil && !searchQueryStorage.isEmpty {
            selectNeighbor(around: previousIndex)
        } else {
            selectedRegisterID = visibleRegisters.first?.id
        }
    }

    func selectPrevious() {
        moveSelection(by: -1)
    }

    func selectNext() {
        moveSelection(by: 1)
    }

    func moveSelection(by delta: Int) {
        let visible = visibleRegisters
        guard !visible.isEmpty else {
            selectedRegisterID = nil
            return
        }
        let currentIndex =
            selectedRegisterID.flatMap { id in
                visible.firstIndex { $0.id == id }
            } ?? 0
        let targetIndex = min(max(currentIndex + delta, 0), visible.count - 1)
        selectedRegisterID = visible[targetIndex].id
    }

    // MARK: - Internal state updates for extensions

    func setPutboards(_ boards: [PutboardSnapshot]) {
        putboards = boards
    }

    func storeDidMutate() {
        onStoreMutated?()
    }

    func showNotice(_ message: String) {
        onNotice?(.notice(message: message))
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
        searchQueryStorage = ""
        searchResetToken += 1
        scrollToStartToken += 1
        selectedRegisterID = visibleRegisters.first?.id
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
