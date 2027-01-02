import Foundation
import SwiftData

/// Owns committed Search reads and one resumable migration per canonical store.
/// Each context lives entirely inside a synchronous actor-isolated fetch.
actor SwiftDataRegisterSearch {
	static let defaultBackfillBatchSize = 100
	let container: ModelContainer
	let backfillBatchSize: Int
	let backfillObserver:
		(@Sendable (SearchTextBackfillBatch) async throws -> Void)?
	let fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)?
	var backfillTask: Task<Void, Never>?
	var backfillError: Error?
	var didCompleteSearchTextBackfill = false

	init(
		container: ModelContainer,
		batchSize: Int = SwiftDataRegisterSearch.defaultBackfillBatchSize,
		observer: (@Sendable (SearchTextBackfillBatch) async throws -> Void)? =
			nil,
		fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)? = nil
	) {
		self.container = container
		self.backfillBatchSize = max(1, batchSize)
		self.backfillObserver = observer
		self.fetchObserver = fetchObserver
	}

	func prepare(_ query: String) async throws {
		try Task.checkCancellation()
		if query.isEmpty {
			startSearchTextBackfillIfNeeded()
		} else {
			try await ensureSearchTextBackfillCompleted()
			try Task.checkCancellation()
		}
	}

	func deduplicatedRegisterBinIDs(_ ids: [UUID]) -> [UUID] {
		var seen = Set<UUID>()
		return ids.filter { seen.insert($0).inserted }
	}

	func summaryPredicate(
		onRegisterBins registerBinIDs: [UUID],
		matching query: String?,
		kind: RegisterKind? = nil
	) -> Predicate<Register> {
		if let kind {
			let ids: [UUID?] = registerBinIDs.map(Optional.some)
			let raw = kind.rawValue
			if let query {
				return #Predicate<Register> { register in
					ids.contains(register.registerBinID)
						&& register.kindRawValue == raw
						&& register.searchableText?.localizedStandardContains(
							query
						) == true
				}
			}
			return #Predicate<Register> { register in
				ids.contains(register.registerBinID)
					&& register.kindRawValue == raw
			}
		}
		if registerBinIDs.count == 1 {
			let registerBinID = registerBinIDs[0]
			if let query {
				return #Predicate<Register> { register in
					register.registerBinID == registerBinID
						&& register.searchableText?.localizedStandardContains(
							query
						) == true
				}
			}
			return #Predicate<Register> { register in
				register.registerBinID == registerBinID
			}
		}
		let optionalRegisterBinIDs: [UUID?] = registerBinIDs.map(Optional.some)
		if let query {
			return #Predicate<Register> { register in
				optionalRegisterBinIDs.contains(register.registerBinID)
					&& register.searchableText?.localizedStandardContains(query)
						== true
			}
		}
		return #Predicate<Register> { register in
			optionalRegisterBinIDs.contains(register.registerBinID)
		}
	}
}
