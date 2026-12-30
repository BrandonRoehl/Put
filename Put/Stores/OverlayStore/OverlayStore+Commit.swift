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

    func canCommitSnapshot(_ snapshot: RegisterSnapshot) async -> Bool {
        await loader.canCommit(snapshot)
    }

    func commitSelected() {
        let generation = beginRegisterAction()
        let task = Task { [weak self] in
            await self?.commitSelectedLazily(generation: generation)
        }
        retainRegisterActionTask(task, generation: generation)
    }

    @discardableResult
    func commitSelectedLazily() async -> RegisterSnapshot? {
        guard !Task.isCancelled else { return nil }
        let generation = beginRegisterAction()
        return await commitSelectedLazily(generation: generation)
    }

    private func commitSelectedLazily(generation: Int) async -> RegisterSnapshot? {
        guard !Task.isCancelled, let id = selectedRegisterID else { return nil }
        guard
            let snapshot = await snapshotForAction(
                id: id,
                generation: generation,
                requiresSelection: true
            )
        else {
            return nil
        }
        guard
            await canCommitAndNotifyNotice(
                snapshot,
                generation: generation,
                requiresSelection: true
            )
        else {
            return nil
        }
        onCommit?(snapshot)
        return snapshot
    }

    func commit(registerID: UUID) {
        let generation = beginRegisterAction()
        let task = Task { [weak self] in
            await self?.commitLazily(registerID: registerID, generation: generation)
        }
        retainRegisterActionTask(task, generation: generation)
    }

    @discardableResult
    func commitLazily(registerID: UUID) async -> RegisterSnapshot? {
        guard !Task.isCancelled else { return nil }
        let generation = beginRegisterAction()
        return await commitLazily(registerID: registerID, generation: generation)
    }

    private func commitLazily(registerID: UUID, generation: Int) async -> RegisterSnapshot? {
        guard !Task.isCancelled else { return nil }
        guard
            let snapshot = await snapshotForAction(
                id: registerID,
                generation: generation,
                requiresSelection: false
            )
        else {
            return nil
        }
        guard
            await canCommitAndNotifyNotice(
                snapshot,
                generation: generation,
                requiresSelection: false
            )
        else {
            return nil
        }
        onCommit?(snapshot)
        return snapshot
    }

    private func canCommitAndNotifyNotice(
        _ snapshot: RegisterSnapshot,
        generation: Int,
        requiresSelection: Bool
    ) async -> Bool {
        let canCommit = await canCommitSnapshot(snapshot)
        guard
            isCurrentRegisterAction(
                generation,
                id: snapshot.id,
                requiresSelection: requiresSelection
            )
        else {
            return false
        }
        if !canCommit {
            showNotice("Locate missing files before copying")
            return false
        }
        return true
    }

    func visibleRegister(atQuickPasteSlot slot: Int) -> RegisterSnapshot? {
        guard slot >= 1, slot <= 9 else { return nil }
        let visible = visibleRegisterSummaries
        guard slot <= visible.count else { return nil }
        return loadedRegister(for: visible[slot - 1].id)?.snapshot
    }

    @discardableResult
    func quickPaste(slot: Int) -> RegisterSnapshot? {
        let generation = beginRegisterAction()
        let task = Task { [weak self] in
            await self?.quickPasteLazily(slot: slot, generation: generation)
        }
        retainRegisterActionTask(task, generation: generation)
        return nil
    }

    @discardableResult
    func quickPasteLazily(slot: Int) async -> RegisterSnapshot? {
        guard !Task.isCancelled else { return nil }
        let generation = beginRegisterAction()
        return await quickPasteLazily(slot: slot, generation: generation)
    }

    private func quickPasteLazily(slot: Int, generation: Int) async -> RegisterSnapshot? {
        guard !Task.isCancelled,
            slot >= 1,
            slot <= 9,
            slot <= visibleRegisterSummaries.count
        else {
            return nil
        }
        let id = visibleRegisterSummaries[slot - 1].id
        guard
            let snapshot = await snapshotForAction(
                id: id,
                generation: generation,
                requiresSelection: false
            ),
            await canCommitSnapshot(snapshot),
            isCurrentRegisterAction(generation, id: id, requiresSelection: false)
        else {
            return nil
        }
        onCommit?(snapshot)
        return snapshot
    }

    private func beginRegisterAction() -> Int {
        pendingRegisterActionTask?.cancel()
        pendingRegisterActionTask = nil
        registerActionGeneration += 1
        return registerActionGeneration
    }

    private func retainRegisterActionTask(
        _ task: Task<RegisterSnapshot?, Never>,
        generation: Int
    ) {
        guard generation == registerActionGeneration else {
            task.cancel()
            return
        }
        pendingRegisterActionTask = task
    }

    private func isCurrentRegisterAction(
        _ generation: Int,
        id: UUID,
        requiresSelection: Bool
    ) -> Bool {
        guard !Task.isCancelled,
            generation == registerActionGeneration,
            isPresented,
            isRegisterBinAccessible(activeRegisterBinID),
            visibleRegisterSummaries.contains(where: { $0.id == id })
        else {
            return false
        }
        return !requiresSelection || selectedRegisterID == id
    }

    private func snapshotForAction(
        id: UUID,
        generation: Int,
        requiresSelection: Bool
    ) async -> RegisterSnapshot? {
        guard isCurrentRegisterAction(generation, id: id, requiresSelection: requiresSelection)
        else {
            return nil
        }
        if let cached = loadedRegister(for: id)?.snapshot {
            return cached
        }
        guard let snapshot = try? await loader.loadSnapshot(id: id),
            isCurrentRegisterAction(generation, id: id, requiresSelection: requiresSelection)
        else {
            return nil
        }
        return snapshot
    }

    /// Relinks exactly one missing reference and reloads the overlay.
    @MainActor
    func relinkMissingReference(
        registerID: UUID,
        referenceIndex: Int,
        to url: URL
    ) async throws {
        guard let store, let fileReferences else {
            throw FileReferenceError.storageFailed
        }
        _ = try await fileReferences.relink(
            registerID: registerID,
            referenceIndex: referenceIndex,
            to: url,
            in: store
        )
        reloadRegisters()
    }

    /// Opens the standard file/directory picker for one missing reference.
    @MainActor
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
                try? await self?.relinkMissingReference(
                    registerID: registerID,
                    referenceIndex: referenceIndex,
                    to: url
                )
            }
        }
    }
}
