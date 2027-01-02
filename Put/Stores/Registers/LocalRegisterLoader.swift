import Foundation

/// Request observed by a local loading hook so tests can gate or cancel work
/// deterministically without a SwiftData container.
nonisolated enum LocalRegisterLoadRequest: Equatable, Sendable {
	case summaries(index: Int, registerBinID: UUID, query: String)
	case sourceApps(index: Int, registerBinIDs: [UUID])
	case loadRegisters(index: Int, ids: [UUID])
	case loadSnapshot(id: UUID)
	case canCommit(id: UUID)
}

/// In-memory `RegisterLoading` adapter for SwiftUI previews and deterministic
/// overlay tests. It preserves production summary ordering, localized Search
/// matching, viewport presentation building, snapshot-only reads, and
/// fresh file-health checks without requiring a SwiftData container.
actor LocalRegisterLoader: RegisterLoading {
	typealias PresentationBuilder =
		@Sendable (
			RegisterSnapshot,
			[MissingFileReference]
		) throws -> LoadedRegister

	var snapshots: [UUID: RegisterSnapshot]
	var missingReferences: [UUID: [MissingFileReference]]
	var healthResults: [UUID: Bool]
	let onRequest: (@Sendable (LocalRegisterLoadRequest) async throws -> Void)?
	let makePresentation: PresentationBuilder
	var summaryCount = 0
	var sourceAppCount = 0
	var viewportCount = 0

	init(
		registers: [RegisterSnapshot] = [],
		missingReferences: [UUID: [MissingFileReference]] = [:],
		healthResults: [UUID: Bool] = [:],
		onRequest: (
			@Sendable (LocalRegisterLoadRequest) async throws -> Void
		)? = nil,
		makePresentation: @escaping PresentationBuilder = {
			try RegisterCardPresentationBuilder.makeCancellable(
				register: $0,
				missingReferences: $1
			)
		}
	) {
		var keyed: [UUID: RegisterSnapshot] = [:]
		for register in registers {
			keyed[register.id] = register
		}
		self.snapshots = keyed
		self.missingReferences = missingReferences
		self.healthResults = healthResults
		self.onRequest = onRequest
		self.makePresentation = makePresentation
	}

	func replaceRegisters(_ registers: [RegisterSnapshot]) {
		var keyed: [UUID: RegisterSnapshot] = [:]
		for register in registers {
			keyed[register.id] = register
		}
		snapshots = keyed
	}

	func setMissingReferences(
		_ references: [MissingFileReference],
		for id: UUID
	) {
		missingReferences[id] = references
	}

	func setHealth(_ healthy: Bool, for id: UUID) {
		healthResults[id] = healthy
	}

	func orderedSnapshots(onRegisterBins registerBinIDs: [UUID])
		-> [RegisterSnapshot]
	{
		if registerBinIDs.count == 1 {
			let registerBinID = registerBinIDs[0]
			return snapshots.values
				.filter { $0.registerBinID == registerBinID }
				.sorted { StorageSnapshotSorting.registers($0, $1) }
		}
		let registerBinOrder = Dictionary(
			uniqueKeysWithValues: registerBinIDs.enumerated().map { ($1, $0) }
		)
		let selected = Set(registerBinIDs)
		return snapshots.values
			.filter { snapshot in
				snapshot.registerBinID.map(selected.contains) ?? false
			}
			.sorted { lhs, rhs in
				StorageSnapshotSorting.multiRegisterBinRegisterOrder(
					lhsEntry: lhs.entryTime,
					lhsRegisterBinIndex: lhs.registerBinID.flatMap {
						registerBinOrder[$0]
					} ?? Int.max,
					lhsID: lhs.id,
					rhsEntry: rhs.entryTime,
					rhsRegisterBinIndex: rhs.registerBinID.flatMap {
						registerBinOrder[$0]
					} ?? Int.max,
					rhsID: rhs.id
				)
			}
	}

	func deduplicated(_ ids: [UUID]) -> [UUID] {
		var seen = Set<UUID>()
		return ids.filter { seen.insert($0).inserted }
	}
}
