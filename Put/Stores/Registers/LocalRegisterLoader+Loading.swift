import Foundation

extension LocalRegisterLoader {
	func sourceApps(
		onRegisterBins registerBinIDs: [UUID]
	) async throws -> [SearchSourceAppOption] {
		try Task.checkCancellation()
		let boards = deduplicated(registerBinIDs)
		guard !boards.isEmpty else { return [] }
		sourceAppCount += 1
		try await onRequest?(
			.sourceApps(index: sourceAppCount, registerBinIDs: boards)
		)
		try Task.checkCancellation()
		let selected = Set(boards)
		let scoped = snapshots.values.filter { snapshot in
			snapshot.registerBinID.map(selected.contains) ?? false
		}
		try Task.checkCancellation()
		return SearchSourceAppOption.options(from: Array(scoped))
	}

	func loadRegisters(ids: [UUID]) async throws -> [LoadedRegister] {
		try Task.checkCancellation()
		viewportCount += 1
		let uniqueIDs = deduplicated(ids)
		try await onRequest?(
			.loadRegisters(index: viewportCount, ids: uniqueIDs)
		)
		try Task.checkCancellation()
		var loaded: [LoadedRegister] = []
		loaded.reserveCapacity(uniqueIDs.count)
		for (index, id) in uniqueIDs.enumerated() {
			if index % 32 == 0 {
				try Task.checkCancellation()
			}
			guard let snapshot = snapshots[id] else { continue }
			try Task.checkCancellation()
			loaded.append(
				try makePresentation(snapshot, missingReferences[id] ?? [])
			)
		}
		try Task.checkCancellation()
		return loaded
	}

	func loadSnapshot(id: UUID) async throws -> RegisterSnapshot? {
		try Task.checkCancellation()
		try await onRequest?(.loadSnapshot(id: id))
		try Task.checkCancellation()
		return snapshots[id]
	}

	func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
		guard !Task.isCancelled else { return false }
		do {
			try await onRequest?(.canCommit(id: snapshot.id))
		} catch {
			return false
		}
		guard !Task.isCancelled else { return false }
		if let health = healthResults[snapshot.id] {
			return health
		}
		if let missing = missingReferences[snapshot.id] {
			return missing.isEmpty
		}
		return snapshot.localFileReferences.isEmpty
	}
}
