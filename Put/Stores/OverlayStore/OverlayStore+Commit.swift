import AppKit
import Foundation

extension OverlayStore {
	var selectedRegister: RegisterSnapshot? {
		guard let selectedRegisterID,
			visibleRegisterSummaries.contains(where: {
				$0.id == selectedRegisterID
			})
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

	func commitSelected(onValidated: ((RegisterSnapshot) -> Void)? = nil) {
		let generation = beginRegisterAction()
		let task = Task { [weak self] in
			await self?.commitSelectedLazily(
				generation: generation,
				onValidated: onValidated
			)
		}
		retainRegisterActionTask(task, generation: generation)
	}

	@discardableResult
	func commitSelectedLazily() async -> RegisterSnapshot? {
		guard !Task.isCancelled else { return nil }
		let generation = beginRegisterAction()
		return await commitSelectedLazily(
			generation: generation,
			onValidated: nil
		)
	}

	private func commitSelectedLazily(
		generation: Int,
		onValidated: ((RegisterSnapshot) -> Void)?
	) async -> RegisterSnapshot? {
		guard !Task.isCancelled, let id = selectedRegisterID else { return nil }
		guard
			let snapshot = await snapshotForAction(
				id: id,
				generation: generation,
				requiresSelection: true
			),
			await canCommitSnapshot(snapshot),
			isRegisterAccessible(snapshot),
			isCurrentRegisterAction(generation, id: id, requiresSelection: true)
		else {
			return nil
		}
		(onValidated ?? onCommit)?(snapshot)
		return snapshot
	}

	func commit(registerID: UUID) {
		let generation = beginRegisterAction()
		let task = Task { [weak self] in
			await self?.commitLazily(
				registerID: registerID,
				generation: generation
			)
		}
		retainRegisterActionTask(task, generation: generation)
	}

	@discardableResult
	func commitLazily(registerID: UUID) async -> RegisterSnapshot? {
		guard !Task.isCancelled else { return nil }
		let generation = beginRegisterAction()
		return await commitLazily(
			registerID: registerID,
			generation: generation
		)
	}

	private func commitLazily(registerID: UUID, generation: Int) async
		-> RegisterSnapshot?
	{
		guard !Task.isCancelled else { return nil }
		guard
			let snapshot = await snapshotForAction(
				id: registerID,
				generation: generation,
				requiresSelection: false
			),
			await canCommitSnapshot(snapshot),
			isRegisterAccessible(snapshot),
			isCurrentRegisterAction(
				generation,
				id: registerID,
				requiresSelection: false
			)
		else {
			return nil
		}
		onCommit?(snapshot)
		return snapshot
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

	private func quickPasteLazily(slot: Int, generation: Int) async
		-> RegisterSnapshot?
	{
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
			isRegisterAccessible(snapshot),
			isCurrentRegisterAction(
				generation,
				id: id,
				requiresSelection: false
			)
		else {
			return nil
		}
		onCommit?(snapshot)
		return snapshot
	}
}
