import Foundation
import SwiftData

/// Background SwiftData reader for lightweight summaries, search, and viewport
/// Register snapshots plus their derived card presentations.
actor SwiftDataRegisterLoader: RegisterLoading {
	static let maxConcurrentPresentations = 4

	typealias PresentationBuilder =
		@Sendable (
			RegisterSnapshot,
			[MissingFileReference]
		) throws -> LoadedRegister

	let container: ModelContainer
	let fileReferences: (any MissingReferenceChecking)?
	private let search: SwiftDataRegisterSearch
	let fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)?
	let makePresentation: PresentationBuilder

	init(
		container: ModelContainer,
		fileReferences: (any MissingReferenceChecking)? = nil,
		search: SwiftDataRegisterSearch? = nil,
		searchTextBackfillBatchSize: Int = SwiftDataRegisterSearch
			.defaultBackfillBatchSize,
		searchTextBackfillObserver: (
			@Sendable (SearchTextBackfillBatch) async throws -> Void
		)? =
			nil,
		fetchObserver: (@Sendable (RegisterFetchObservation) -> Void)? = nil,
		makePresentation: @escaping PresentationBuilder = {
			try RegisterCardPresentationBuilder.makeCancellable(
				register: $0,
				missingReferences: $1
			)
		}
	) {
		self.container = container
		self.fileReferences = fileReferences
		self.search =
			search
			?? SwiftDataRegisterSearch(
				container: container,
				batchSize: searchTextBackfillBatchSize,
				observer: searchTextBackfillObserver,
				fetchObserver: fetchObserver
			)
		self.fetchObserver = fetchObserver
		self.makePresentation = makePresentation
	}

	func summaries(
		onRegisterBin registerBinID: UUID,
		matching query: String
	) async throws -> RegisterSummaryList {
		try await summaries(onRegisterBins: [registerBinID], matching: query)
	}

	func summaries(
		onRegisterBins registerBinIDs: [UUID],
		matching query: String
	) async throws -> RegisterSummaryList {
		try await search.summaries(
			onRegisterBins: registerBinIDs,
			matching: query
		)
	}

	func summaries(
		onRegisterBins ids: [UUID],
		matching query: String,
		filters: SearchFilters,
		now: Date,
		calendar: Calendar,
		cachedActive: [RegisterSummary]? = nil
	) async throws -> RegisterSummaryList {
		try await search.summaries(
			onRegisterBins: ids,
			matching: query,
			filters: filters,
			now: now,
			calendar: calendar,
			cachedActive: cachedActive
		)
	}

	func sourceApps(onRegisterBins ids: [UUID]) async throws
		-> [SearchSourceAppOption]
	{
		try await search.sourceApps(onRegisterBins: ids)
	}

	func loadSnapshot(id: UUID) async throws -> RegisterSnapshot? {
		try Task.checkCancellation()
		let context = ModelContext(container)
		let descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in register.id == id }
		)
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: .loadSnapshot,
				properties: nil,
				fetchLimit: descriptor.fetchLimit,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		guard let model = models.first else { return nil }
		return RegisterSnapshot(model: model)
	}

	func canCommit(_ snapshot: RegisterSnapshot) async -> Bool {
		guard !Task.isCancelled else { return false }
		guard let fileReferences else {
			return !Task.isCancelled
				&& snapshot.localFileReferences.isEmpty
		}
		let missing = fileReferences.missingReferences(for: snapshot)
		guard !Task.isCancelled else { return false }
		return missing.isEmpty
	}
}
