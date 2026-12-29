import AppKit
import Foundation

extension OverlayStore {
    var selectedRegister: RegisterSnapshot? {
        guard let selectedRegisterID else { return nil }
        return visibleRegisters.first { $0.id == selectedRegisterID }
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
        guard let register = visibleRegisters.first(where: { $0.id == registerID }),
            canCommit(register)
        else {
            return
        }
        onCommit?(register)
    }

    func visibleRegister(atQuickPasteSlot slot: Int) -> RegisterSnapshot? {
        guard slot >= 1, slot <= 9 else { return nil }
        let visible = visibleRegisters
        guard slot <= visible.count else { return nil }
        return visible[slot - 1]
    }

    @discardableResult
    func quickPaste(slot: Int) -> RegisterSnapshot? {
        guard isPresented,
            let register = visibleRegister(atQuickPasteSlot: slot),
            canCommit(register)
        else {
            return nil
        }
        onCommit?(register)
        return register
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
}
