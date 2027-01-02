import Foundation
import Testing

@testable import Put

extension MCPLockedRegisterBinExclusionTests {
	func assertLockedExclusion(
		service: PutMCPToolService,
		fixture: Fixture
	) async throws {
		let lockedID = fixture.lockedBoard.id.uuidString
		let lockedRegisterID = fixture.lockedRegister.id.uuidString

		let listResult = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boards = try #require(
			listResult.objectValue?["registerBins"]?.arrayValue
		)
		let boardIDs = boards.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(boardIDs.contains(historyID.uuidString))
		#expect(boardIDs.contains(fixture.visibleBoard.id.uuidString))
		#expect(!boardIDs.contains(lockedID))
		#expect(
			!boards.contains {
				$0.objectValue?["name"]?.stringValue == "Locked"
			}
		)
		try assertJSONDoesNotContain(listResult, "Locked")

		let searchResult = try await service.callTool(
			name: "search_registers",
			arguments: ["query": .string("confidential")]
		)
		#expect(
			searchResult.objectValue?["registers"]?.arrayValue?.isEmpty == true
		)
		try assertJSONDoesNotContain(searchResult, "Confidential locked item")
		let allSearch = try await service.callTool(
			name: "search_registers",
			arguments: ["limit": .integer(100)]
		)
		let searchIDs = try #require(
			allSearch.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(searchIDs.contains(fixture.historyRegister.id.uuidString))
		#expect(searchIDs.contains(fixture.visibleRegister.id.uuidString))
		#expect(!searchIDs.contains(lockedRegisterID))
		await #expect(
			throws: MCPToolServiceError.toolError("Bin not found")
		) {
			try await service.callTool(
				name: "search_registers",
				arguments: ["register_bin_id": .string(lockedID)]
			)
		}

		let recentResult = try await service.callTool(
			name: "list_recent_registers",
			arguments: ["limit": .integer(100)]
		)
		let recentIDs = try #require(
			recentResult.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(recentIDs.contains(fixture.historyRegister.id.uuidString))
		#expect(recentIDs.contains(fixture.visibleRegister.id.uuidString))
		#expect(!recentIDs.contains(lockedRegisterID))
		try assertJSONDoesNotContain(recentResult, "Confidential locked item")
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["register_bin_id": .string(lockedID)]
			)
		}

		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(lockedRegisterID)]
			)
		}
		let visibleDetail = try await service.callTool(
			name: "get_register",
			arguments: ["id": .string(fixture.visibleRegister.id.uuidString)]
		)
		#expect(
			visibleDetail.objectValue?["text"]?.stringValue
				== "Public visible item"
		)

		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(
						fixture.visibleRegister.id.uuidString
					),
					"register_bin_id": .string(lockedID),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(lockedRegisterID),
					"register_bin_id": .string(
						fixture.visibleBoard.id.uuidString
					),
				]
			)
		}
		#expect(
			try fixture.store.register(id: fixture.visibleRegister.id)?
				.registerBinID == fixture.visibleBoard.id
		)
		#expect(
			try fixture.store.register(id: fixture.lockedRegister.id)?
				.registerBinID == fixture.lockedBoard.id
		)
	}
}
