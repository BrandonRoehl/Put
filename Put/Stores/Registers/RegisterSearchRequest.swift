import Foundation

/// Lightweight Register identity used to select bounded external Search winners
/// before preview fields are loaded.
nonisolated struct RegisterSearchRow: Equatable, Sendable {
	let id: UUID
	let registerBinID: UUID?
	let entryTime: Date?
}

/// App Intents break ties by RegisterBin order. MCP breaks ties by UUID alone.
nonisolated struct RegisterSearchRequest: Sendable {
	enum Scope: Sendable {
		case ordered([UUID])
		case unordered(Set<UUID>)
	}

	let boardIDs: Set<UUID>
	let query: String
	let kind: RegisterKind?
	let limit: Int
	private let rank: [UUID: Int]

	init(scope: Scope, query: String, kind: RegisterKind?, limit: Int = .max) {
		self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
		self.kind = kind
		self.limit = max(0, limit)
		switch scope {
		case .ordered(let ids):
			boardIDs = Set(ids)
			rank = Dictionary(
				ids.enumerated().map { ($1, $0) },
				uniquingKeysWith: min
			)
		case .unordered(let ids):
			boardIDs = ids
			rank = [:]
		}
	}

	func precedes(_ lhs: RegisterSearchRow, _ rhs: RegisterSearchRow) -> Bool {
		StorageSnapshotSorting.multiRegisterBinRegisterOrder(
			lhsEntry: lhs.entryTime,
			lhsRegisterBinIndex: lhs.registerBinID.flatMap { rank[$0] } ?? 0,
			lhsID: lhs.id,
			rhsEntry: rhs.entryTime,
			rhsRegisterBinIndex: rhs.registerBinID.flatMap { rank[$0] } ?? 0,
			rhsID: rhs.id
		)
	}

	func precedes(_ lhs: RegisterSnapshot, _ rhs: RegisterSnapshot) -> Bool {
		precedes(
			RegisterSearchRow(
				id: lhs.id,
				registerBinID: lhs.registerBinID,
				entryTime: lhs.entryTime
			),
			RegisterSearchRow(
				id: rhs.id,
				registerBinID: rhs.registerBinID,
				entryTime: rhs.entryTime
			)
		)
	}
}
