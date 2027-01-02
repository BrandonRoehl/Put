import Foundation
import Testing

@testable import Put

extension MCPLockedRegisterBinExclusionTests {
	@Test func serviceConsumesInjectedAccessSeamInsteadOfReadingLockStorage()
		async throws
	{
		let fixture = try makeFixture()
		let otherBoard = try MCPTestSupport.saveBoard(
			name: "Other",
			color: .green,
			order: 3,
			in: fixture.store
		)
		let otherRegister = try MCPTestSupport.saveRegister(
			boardID: otherBoard.id,
			text: "Other board item",
			entryTime: base.addingTimeInterval(4),
			in: fixture.store
		)
		// Store lock hides visibleBoard; injected fake hides lockedBoard instead.
		try fixture.store.setLockedRegisterBinIDs([fixture.visibleBoard.id])
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [fixture.lockedBoard.id]
		let service = PutMCPToolService(store: fixture.store, access: access)

		// The service follows the injected seam, not the store's lock setting.
		let list = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boardIDs = try #require(
			list.objectValue?["registerBins"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(!boardIDs.contains(fixture.lockedBoard.id.uuidString))
		#expect(boardIDs.contains(fixture.visibleBoard.id.uuidString))
		#expect(boardIDs.contains(otherBoard.id.uuidString))

		let visibleDetail = try await service.callTool(
			name: "get_register",
			arguments: ["id": .string(fixture.visibleRegister.id.uuidString)]
		)
		#expect(
			visibleDetail.objectValue?["id"]?.stringValue
				== fixture.visibleRegister.id.uuidString
		)
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(fixture.lockedRegister.id.uuidString)]
			)
		}

		let search = try await service.callTool(
			name: "search_registers",
			arguments: ["query": .string("Other board")]
		)
		let searchIDs = try #require(
			search.objectValue?["registers"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(searchIDs == [otherRegister.id.uuidString])

		// Destination accessible to the seam permits the move even though the
		// store's real lock set contains a different board.
		let moved = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(fixture.visibleRegister.id.uuidString),
				"register_bin_id": .string(otherBoard.id.uuidString),
			]
		)
		#expect(
			moved.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue
				== otherBoard.id.uuidString
		)

		// Clearing the injected lock exposes that board even with the store lock
		// still set; the service never reads lock storage directly.
		access.lockedBoardIDs = []
		let unlockedDetail = try await service.callTool(
			name: "get_register",
			arguments: ["id": .string(fixture.lockedRegister.id.uuidString)]
		)
		#expect(
			unlockedDetail.objectValue?["id"]?.stringValue
				== fixture.lockedRegister.id.uuidString
		)
		#expect(
			try fixture.store.lockedRegisterBinIDs() == [
				fixture.visibleBoard.id
			]
		)
	}

	@Test func productionWiringAndDefaultSettingsModelUseRealLockAwareAccess()
		async throws
	{
		let fixture = try makeFixture()
		try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])

		let services = PutAppServices(store: fixture.store)
		let servicesBoardIDs = try services.access.accessibleRegisterBins(
			in: fixture.store
		).map(\.id)
		#expect(!servicesBoardIDs.contains(fixture.lockedBoard.id))
		#expect(
			try services.intentService.accessibleRegisterBins().map(\.id)
				== servicesBoardIDs
		)
		let service = PutMCPToolService(
			store: services.store,
			access: services.access
		)
		let list = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boardIDs = try #require(
			list.objectValue?["registerBins"]?.arrayValue
		)
		.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(!boardIDs.contains(fixture.lockedBoard.id.uuidString))

		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: fixture.store,
			listener: listener,
			tokenGenerator: { "locked-test-token" }
		)
		await model.setEnabled(true)
		let listBody = try MCPTestSupport.data(
			MCPTestSupport.requestBody(
				id: .integer(1),
				method: "tools/call",
				params: .object([
					"name": .string("list_register_bins"),
					"arguments": .object([:]),
				])
			)
		)
		let response = try #require(
			await listener.respond(token: "locked-test-token", body: listBody)
		)
		let root = try MCPTestSupport.responseObject(response)
		let result = try #require(root["result"]?.objectValue)
		#expect(result["isError"]?.boolValue == false)
		let payload = try #require(result["structuredContent"]?.objectValue)
		let boards = try #require(payload["registerBins"]?.arrayValue)
		let ids = boards.compactMap { $0.objectValue?["id"]?.stringValue }
		#expect(!ids.contains(fixture.lockedBoard.id.uuidString))
		#expect(ids.contains(fixture.visibleBoard.id.uuidString))

		let getBody = try MCPTestSupport.data(
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "tools/call",
				params: .object([
					"name": .string("get_register"),
					"arguments": .object([
						"id": .string(fixture.lockedRegister.id.uuidString)
					]),
				])
			)
		)
		let errorResponse = try #require(
			await listener.respond(token: "locked-test-token", body: getBody)
		)
		let errorRoot = try MCPTestSupport.responseObject(errorResponse)
		let errorResult = try #require(errorRoot["result"]?.objectValue)
		#expect(errorResult["isError"]?.boolValue == true)
		let content = try #require(errorResult["content"]?.arrayValue)
		#expect(
			content.first?.objectValue?["text"]?.stringValue
				== "Register not found"
		)
		#expect(errorResult["structuredContent"] == nil)
	}
}
