import Foundation
import Testing

@testable import Put

extension MCPJSONRPCHandlerTests {
	@Test func toolsCallDispatchesWriteToolsAndReturnsToolErrors() async throws
	{
		let store = try MCPTestSupport.makeStore()
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 1,
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let registerID = UUID()
		_ = try MCPTestSupport.saveRegister(
			id: registerID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Move via handler",
			captureTime: MCPTestSupport.base.addingTimeInterval(2),
			entryTime: MCPTestSupport.base.addingTimeInterval(10),
			in: store
		)
		let moveDate = MCPTestSupport.base.addingTimeInterval(100)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: access,
			now: { moveDate },
			onStoreMutated: { refreshCount += 1 }
		)
		let handler = MCPJSONRPCHandler(toolService: service, appVersion: "1.0")

		let blank = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(1),
				method: "tools/call",
				params: .object([
					"name": .string("create_register_bin"),
					"arguments": .object(["name": .string("   ")]),
				])
			)
		)
		let blankResult = try #require(
			try MCPTestSupport.responseObject(blank)["result"]?.objectValue
		)
		#expect(blankResult["isError"]?.boolValue == true)
		#expect(
			blankResult["content"]?.arrayValue?.first?.objectValue?["text"]?
				.stringValue
				== "Name cannot be blank"
		)
		#expect(refreshCount == 0)

		let created = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "tools/call",
				params: .object([
					"name": .string("create_register_bin"),
					"arguments": .object([
						"name": .string("  Handler Board  "),
						"color": .string("pink"),
					]),
				])
			)
		)
		let createdResult = try #require(
			try MCPTestSupport.responseObject(created)["result"]?.objectValue
		)
		#expect(createdResult["isError"]?.boolValue == false)
		let createdSummary = try #require(
			createdResult["structuredContent"]?.objectValue
		)
		#expect(createdSummary["name"]?.stringValue == "Handler Board")
		#expect(createdSummary["color"]?.stringValue == "pink")
		#expect(createdSummary["register_count"]?.intValue == 0)
		let boardIDString = try #require(createdSummary["id"]?.stringValue)
		let boardID = try #require(UUID(uuidString: boardIDString))
		#expect(refreshCount == 1)

		let lockedTarget = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(3),
				method: "tools/call",
				params: .object([
					"name": .string("move_register"),
					"arguments": .object([
						"register_id": .string(registerID.uuidString),
						"register_bin_id": .string(locked.id.uuidString),
					]),
				])
			)
		)
		let lockedResult = try #require(
			try MCPTestSupport.responseObject(lockedTarget)["result"]?
				.objectValue
		)
		#expect(lockedResult["isError"]?.boolValue == true)
		#expect(
			lockedResult["content"]?.arrayValue?.first?.objectValue?["text"]?
				.stringValue
				== "Bin not found"
		)
		#expect(lockedResult["structuredContent"] == nil)
		#expect(refreshCount == 1)
		#expect(
			try store.register(id: registerID)?.registerBinID
				== RegisterBinIdentifiers.clipboardHistory
		)

		let moved = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(4),
				method: "tools/call",
				params: .object([
					"name": .string("move_register"),
					"arguments": .object([
						"register_id": .string(registerID.uuidString),
						"register_bin_id": .string(boardID.uuidString),
					]),
				])
			)
		)
		let movedResult = try #require(
			try MCPTestSupport.responseObject(moved)["result"]?.objectValue
		)
		#expect(movedResult["isError"]?.boolValue == false)
		let movedSummary = try #require(
			movedResult["structuredContent"]?.objectValue
		)
		#expect(movedSummary["id"]?.stringValue == registerID.uuidString)
		#expect(
			movedSummary["registerBin"]?.objectValue?["id"]?.stringValue
				== boardID.uuidString
		)
		#expect(
			movedSummary["registerBin"]?.objectValue?["register_count"]?
				.intValue == 1
		)
		#expect(refreshCount == 2)
		#expect(try store.register(id: registerID)?.registerBinID == boardID)
	}
}
