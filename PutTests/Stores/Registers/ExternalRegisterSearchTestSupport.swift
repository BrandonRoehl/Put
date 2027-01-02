import Foundation
import SwiftData
import Testing

@testable import Put

enum ExternalRegisterSearchTestSupport {
	static let previewProperties = [
		"id", "registerBinID", "kindRawValue", "text", "sourceAppBundleID",
		"sourceAppName", "captureTime", "entryTime",
	]
	static let orderingProperties = ["id", "registerBinID", "entryTime"]

	static func insert(
		into store: SwiftDataPutStore,
		id: UUID = UUID(),
		boardID: UUID,
		kind: RegisterKind = .text,
		text: String,
		entryTime: Date,
		sourceAppName: String? = nil
	) {
		store.context.insert(
			Register(
				id: id,
				registerBinID: boardID,
				kindRawValue: kind.rawValue,
				text: text,
				sourceAppName: sourceAppName,
				searchableText: text,
				isSyncEligible: kind.supportsSync,
				captureTime: entryTime,
				entryTime: entryTime,
				updatedAt: entryTime
			)
		)
	}

	static func referenceOrder(
		store: SwiftDataPutStore,
		scope: [UUID],
		query: String,
		mcpTieBreak: Bool,
		kind: RegisterKind? = nil
	) throws -> [UUID] {
		let rank = Dictionary(
			uniqueKeysWithValues: scope.enumerated().map { ($1, $0) }
		)
		let rows = try store.registers().filter { register in
			guard let owner = register.registerBinID, rank[owner] != nil
			else { return false }
			if let kind, register.kind != kind { return false }
			return query.isEmpty
				|| register.text?.localizedStandardContains(query) == true
		}
		return rows.sorted { lhs, rhs in
			let lhsEntry = lhs.entryTime ?? .distantPast
			let rhsEntry = rhs.entryTime ?? .distantPast
			if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
			if !mcpTieBreak {
				let lhsRank = lhs.registerBinID.flatMap { rank[$0] } ?? 0
				let rhsRank = rhs.registerBinID.flatMap { rank[$0] } ?? 0
				if lhsRank != rhsRank { return lhsRank < rhsRank }
			}
			return lhs.id.uuidString < rhs.id.uuidString
		}.map(\.id)
	}

	static func mcpRegisterIDs(
		_ service: PutMCPToolService,
		arguments: [String: MCPJSONValue]
	) async throws -> [String] {
		let response = try await service.callTool(
			name: "search_registers",
			arguments: arguments
		)
		return try #require(response.objectValue?["registers"]?.arrayValue)
			.compactMap { $0.objectValue?["id"]?.stringValue }
	}

	static func assertBoundedFetches(
		_ observations: [RegisterFetchObservation],
		query: String,
		orderingRows: Int,
		previewRows: Int,
		limit: Int
	) {
		let searchObservations = observations.filter {
			switch $0.purpose {
			case .searchOrdering, .searchPreview: true
			default: false
			}
		}
		#expect(searchObservations.count == 2)
		#expect(
			searchObservations.first?.purpose == .searchOrdering(query: query)
		)
		#expect(searchObservations.first?.properties == orderingProperties)
		#expect(searchObservations.first?.fetchLimit == nil)
		#expect(searchObservations.first?.resultCount == orderingRows)
		#expect(
			searchObservations.last?.purpose == .searchPreview(query: query)
		)
		#expect(searchObservations.last?.properties == previewProperties)
		#expect(searchObservations.last?.fetchLimit == nil)
		#expect(searchObservations.last?.resultCount == previewRows)
		#expect(previewRows <= limit)
		assertNoExpensiveProperties(searchObservations)
	}

	static func assertNoExpensiveProperties(
		_ observations: [RegisterFetchObservation]
	) {
		for observation in observations {
			let properties = observation.properties ?? []
			#expect(!properties.contains("searchableText"))
			#expect(!properties.contains("snapshotPayload"))
			#expect(!properties.contains("localPayload"))
			#expect(!properties.contains("localMetadataPayload"))
		}
	}
}
