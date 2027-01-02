import Foundation
import Testing

@testable import Put

extension MCPWriteToolTests {
	@Test
	func writeToolsRunSharedOverlayAndSyncRefreshHooksThroughSettingsModel()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let access = FakeRegisterBinAccess()
		let now = base.addingTimeInterval(250)
		let services = PutAppServices(
			store: store,
			access: access,
			now: { now }
		)
		var reloadCount = 0
		var syncCount = 0
		services.configureRefreshHooks(
			reloadOverlay: { reloadCount += 1 },
			refreshSync: { syncCount += 1 },
			presentOverlay: {}
		)
		let listener = FakeMCPListener()
		let model = MCPSettingsModel(
			store: store,
			listener: listener,
			access: access,
			tokenGenerator: { "write-token" },
			now: { now },
			onStoreMutated: { services.notifyStoreMutated() }
		)
		await model.setEnabled(true)

		func invoke(
			id: Int,
			name: String,
			arguments: [String: MCPJSONValue]
		) async throws -> [String: MCPJSONValue] {
			let body = try MCPTestSupport.data(
				MCPTestSupport.requestBody(
					id: .integer(id),
					method: "tools/call",
					params: .object([
						"name": .string(name),
						"arguments": .object(arguments),
					])
				)
			)
			let response = await model.handleHTTPRequest(
				MCPHTTPRequest(
					method: "POST",
					path: "/mcp",
					headers: ["Authorization": "Bearer \(model.token)"],
					body: body
				)
			)
			#expect(response.statusCode == 200)
			let root = try #require(
				try MCPTestSupport.decode(response).objectValue
			)
			return try #require(root["result"]?.objectValue)
		}

		let created = try await invoke(
			id: 1,
			name: "create_register_bin",
			arguments: ["name": .string("  MCP Made  ")]
		)
		#expect(created["isError"]?.boolValue == false)
		let createdSummary = try #require(
			created["structuredContent"]?.objectValue
		)
		#expect(createdSummary["name"]?.stringValue == "MCP Made")
		let boardIDString = try #require(createdSummary["id"]?.stringValue)
		let boardID = try #require(UUID(uuidString: boardIDString))
		#expect(reloadCount == 1)
		#expect(syncCount == 1)

		let registerID = UUID()
		_ = try MCPTestSupport.saveRegister(
			id: registerID,
			boardID: historyID,
			text: "Hook me",
			entryTime: base,
			in: store
		)
		let moved = try await invoke(
			id: 2,
			name: "move_register",
			arguments: [
				"register_id": .string(registerID.uuidString),
				"register_bin_id": .string(boardID.uuidString),
			]
		)
		#expect(moved["isError"]?.boolValue == false)
		let movedSummary = try #require(moved["structuredContent"]?.objectValue)
		#expect(
			movedSummary["registerBin"]?.objectValue?["id"]?.stringValue
				== boardID.uuidString
		)
		#expect(date(from: movedSummary["entry_time"]) == now)
		#expect(reloadCount == 2)
		#expect(syncCount == 2)

		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			color: .red,
			order: 2,
			in: store
		)
		access.lockedBoardIDs.insert(locked.id)
		let rejected = try await invoke(
			id: 3,
			name: "move_register",
			arguments: [
				"register_id": .string(registerID.uuidString),
				"register_bin_id": .string(locked.id.uuidString),
			]
		)
		#expect(rejected["isError"]?.boolValue == true)
		#expect(rejected["structuredContent"] == nil)
		let content = try #require(rejected["content"]?.arrayValue)
		#expect(
			content.first?.objectValue?["text"]?.stringValue == "Bin not found"
		)
		#expect(reloadCount == 2)
		#expect(syncCount == 2)

		let blank = try await invoke(
			id: 4,
			name: "create_register_bin",
			arguments: ["name": .string("   ")]
		)
		#expect(blank["isError"]?.boolValue == true)
		let blankContent = try #require(blank["content"]?.arrayValue)
		#expect(
			blankContent.first?.objectValue?["text"]?.stringValue
				== "Name cannot be blank"
		)
		#expect(reloadCount == 2)
		#expect(syncCount == 2)
	}
}
