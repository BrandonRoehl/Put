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
    private(set) var missingReferencesByRegisterID: [UUID: [MissingFileReference]] = [:]

    @ObservationIgnored
    private let store: (any PutStore)?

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

    func missingReferences(for registerID: UUID) -> [MissingFileReference] {
        missingReferencesByRegisterID[registerID] ?? []
    }

    func canCommit(_ register: RegisterSnapshot) -> Bool {
        guard let fileReferences else {
            return register.localFileReferences.isEmpty
        }
        return fileReferences.missingReferences(for: register).isEmpty
    }

    func commitSelected() {
        guard let selectedRegister, canCommit(selectedRegister) else { return }
        onCommit?(selectedRegister)
    }

    func commit(registerID: UUID) {
        guard let register = registers.first(where: { $0.id == registerID }),
            canCommit(register)
        else {
            return
        }
        onCommit?(register)
    }

    /// Relinks exactly one missing reference and reloads the overlay.
    func relinkMissingReference(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL
    ) throws {
        guard let store, let fileReferences else {
            throw FileReferenceError.storageFailed
        }
        _ = try fileReferences.relink(
            registerID: registerID,
            referenceIndex: referenceIndex,
            to: url,
            in: store
        )
        reloadRegisters()
    }

    /// Opens the standard file/directory picker for one missing reference.
    func presentLocatePanel(registerID: UUID, referenceIndex: Int) {
        let panel = NSOpenPanel()
        panel.title = "Locate File"
        panel.prompt = "Locate"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.begin { [weak self] response in
            Task { @MainActor [weak self] in
                guard response == .OK, let url = panel.url else { return }
                try? self?.relinkMissingReference(
                    registerID: registerID,
                    referenceIndex: referenceIndex,
                    to: url
                )
            }
        }
    }

    private func loadRegisters() {
        guard let store else {
            registers = []
            missingReferencesByRegisterID = [:]
            return
        }
        registers = (try? store.clipboardHistoryRegisters()) ?? []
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
