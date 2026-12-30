import AppKit
import Foundation

extension OverlayStore {
    var selectedRegister: RegisterSnapshot? {
        guard let selectedRegisterID,
            visibleRegisterSummaries.contains(where: { $0.id == selectedRegisterID })
        else { return nil }
        return loadedRegister(for: selectedRegisterID)?.snapshot
    }

    func missingReferences(for registerID: UUID) -> [MissingFileReference] {
        loadedRegister(for: registerID)?.presentation.missingReferences ?? []
    }

    func canCommit(_ register: RegisterSnapshot) -> Bool {
        guard let fileReferences else {
            return register.localFileReferences.isEmpty
        }
        return fileReferences.missingReferences(for: register).isEmpty
    }

    func canCommitLoaded(_ loaded: LoadedRegister) -> Bool {
        guard loaded.presentation.missingReferences.isEmpty else { return false }
        guard fileReferences != nil else {
            return loaded.snapshot.localFileReferences.isEmpty
        }
        return true
    }

    func commitSelected() {
        if usesLazyLoading {
            Task { [weak self] in
                _ = await self?.commitSelectedLazily()
            }
            return
        }
        guard let selectedRegister, canCommit(selectedRegister) else { return }
        onCommit?(selectedRegister)
    }

    @discardableResult
    func commitSelectedLazily() async -> RegisterSnapshot? {
        guard let id = selectedRegisterID,
            visibleRegisterSummaries.contains(where: { $0.id == id }),
            let loader
        else {
            return nil
        }
        guard let loaded = try? await loader.loadRegister(id: id) else { return nil }
        guard isPresented, selectedRegisterID == id, canCommitLoaded(loaded) else { return nil }
        onCommit?(loaded.snapshot)
        return loaded.snapshot
    }

    func commit(registerID: UUID) {
        if usesLazyLoading {
            Task { [weak self] in
                _ = await self?.commitLazily(registerID: registerID)
            }
            return
        }
        guard let register = visibleRegisters.first(where: { $0.id == registerID }),
            canCommit(register)
        else {
            return
        }
        onCommit?(register)
    }

    @discardableResult
    func commitLazily(registerID: UUID) async -> RegisterSnapshot? {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }),
            let loader
        else {
            return nil
        }
        guard let loaded = try? await loader.loadRegister(id: registerID) else { return nil }
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }),
            canCommitLoaded(loaded)
        else {
            return nil
        }
        onCommit?(loaded.snapshot)
        return loaded.snapshot
    }

    func visibleRegister(atQuickPasteSlot slot: Int) -> RegisterSnapshot? {
        guard slot >= 1, slot <= 9 else { return nil }
        let visible = visibleRegisterSummaries
        guard slot <= visible.count else { return nil }
        return loadedRegister(for: visible[slot - 1].id)?.snapshot
    }

    @discardableResult
    func quickPaste(slot: Int) -> RegisterSnapshot? {
        if usesLazyLoading {
            Task { [weak self] in
                _ = await self?.quickPasteLazily(slot: slot)
            }
            return nil
        }
        guard isPresented,
            let register = visibleRegister(atQuickPasteSlot: slot),
            canCommit(register)
        else {
            return nil
        }
        onCommit?(register)
        return register
    }

    @discardableResult
    func quickPasteLazily(slot: Int) async -> RegisterSnapshot? {
        guard isPresented,
            slot >= 1,
            slot <= 9,
            slot <= visibleRegisterSummaries.count,
            let loader
        else {
            return nil
        }
        let id = visibleRegisterSummaries[slot - 1].id
        guard let loaded = try? await loader.loadRegister(id: id) else { return nil }
        guard isPresented,
            visibleRegisterSummaries.contains(where: { $0.id == id }),
            canCommitLoaded(loaded)
        else {
            return nil
        }
        onCommit?(loaded.snapshot)
        return loaded.snapshot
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
            Task { [weak self] in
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
