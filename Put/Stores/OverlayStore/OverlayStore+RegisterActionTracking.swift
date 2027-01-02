import Foundation

extension OverlayStore {
	func beginRegisterAction() -> Int {
		pendingRegisterActionTask?.cancel()
		pendingRegisterActionTask = nil
		registerActionGeneration += 1
		return registerActionGeneration
	}

	func retainRegisterActionTask(
		_ task: Task<RegisterSnapshot?, Never>,
		generation: Int
	) {
		guard generation == registerActionGeneration else {
			task.cancel()
			return
		}
		pendingRegisterActionTask = task
	}

	func isCurrentRegisterAction(
		_ generation: Int,
		id: UUID,
		requiresSelection: Bool
	) -> Bool {
		guard !Task.isCancelled,
			generation == registerActionGeneration,
			isPresented,
			isRegisterBinAccessible(activeRegisterBinID),
			isVisibleRegister(id)
		else {
			return false
		}
		return !requiresSelection || selectedRegisterID == id
	}

	func snapshotForAction(
		id: UUID,
		generation: Int,
		requiresSelection: Bool
	) async -> RegisterSnapshot? {
		guard
			isCurrentRegisterAction(
				generation,
				id: id,
				requiresSelection: requiresSelection
			)
		else {
			return nil
		}
		if let cached = loadedRegister(for: id)?.snapshot {
			return cached
		}
		guard let snapshot = try? await loader.loadSnapshot(id: id),
			isRegisterAccessible(snapshot),
			isCurrentRegisterAction(
				generation,
				id: id,
				requiresSelection: requiresSelection
			)
		else {
			return nil
		}
		return snapshot
	}
}
