import Foundation
import Testing

@testable import Put

extension MCPLockedRegisterBinExclusionTests {
	func assertUnlockedAccess(
		service: PutMCPToolService,
		fixture: Fixture,
		refreshCounter: RefreshCounter
	) async throws {
		let lockedID = fixture.lockedBoard.id.uuidString
		let lockedRegisterID = fixture.lockedRegister.id.uuidString

		let listResult = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boardIDs = try #require(
			listResult.objectValue?["registerBins"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(boardIDs.contains(lockedID))

		let search = try await service.callTool(
			name: "search_registers",
			arguments: ["query": .string("confidential")]
		)
		let searchIDs = try #require(
			search.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(searchIDs == [lockedRegisterID])
		let boardSearch = try await service.callTool(
			name: "search_registers",
			arguments: ["register_bin_id": .string(lockedID)]
		)
		let boardSearchIDs = try #require(
			boardSearch.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(boardSearchIDs == [lockedRegisterID])

		let recent = try await service.callTool(
			name: "list_recent_registers",
			arguments: ["register_bin_id": .string(lockedID)]
		)
		let recentIDs = try #require(
			recent.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(recentIDs == [lockedRegisterID])

		let detail = try await service.callTool(
			name: "get_register",
			arguments: ["id": .string(lockedRegisterID)]
		)
		#expect(
			detail.objectValue?["text"]?.stringValue
				== "Confidential locked item"
		)
		#expect(
			detail.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue
				== lockedID
		)
		let sourceApp = try #require(
			detail.objectValue?["source_app"]?.objectValue
		)
		#expect(sourceApp["bundle_id"]?.stringValue == "com.example.Secret")
		#expect(sourceApp["name"]?.stringValue == "SecretApp")

		let movedToVisible = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(lockedRegisterID),
				"register_bin_id": .string(fixture.visibleBoard.id.uuidString),
			]
		)
		#expect(
			movedToVisible.objectValue?["registerBin"]?.objectValue?["id"]?
				.stringValue
				== fixture.visibleBoard.id.uuidString
		)
		#expect(refreshCounter.value == 1)
		#expect(
			try fixture.store.register(id: fixture.lockedRegister.id)?
				.registerBinID == fixture.visibleBoard.id
		)

		let movedBack = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(lockedRegisterID),
				"register_bin_id": .string(lockedID),
			]
		)
		#expect(
			movedBack.objectValue?["registerBin"]?.objectValue?["id"]?
				.stringValue == lockedID
		)
		#expect(refreshCounter.value == 2)
		#expect(
			try fixture.store.register(id: fixture.lockedRegister.id)?
				.registerBinID == fixture.lockedBoard.id
		)
	}
}
