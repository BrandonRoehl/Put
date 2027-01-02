import Foundation
import Testing

@testable import Put

extension MCPJSONRPCHandlerTests {
	@Test func handlerDispatchesGetAndRecentToolsWithEquivalentNotFoundErrors()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 1,
			in: store
		)
		let accessibleID = UUID(
			uuidString: "40000000-0000-0000-0000-000000000001"
		)!
		let lockedID = UUID(uuidString: "40000000-0000-0000-0000-000000000002")!
		let missingID = UUID(
			uuidString: "40000000-0000-0000-0000-000000000003"
		)!
		_ = try MCPTestSupport.saveRegister(
			id: accessibleID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Visible detail",
			entryTime: MCPTestSupport.base.addingTimeInterval(10),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: lockedID,
			boardID: locked.id,
			text: "Locked detail",
			entryTime: MCPTestSupport.base.addingTimeInterval(20),
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let (handler, _) = try makeHandler(store: store, access: access)

		let getResponse = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(1),
				method: "tools/call",
				params: .object([
					"name": .string("get_register"),
					"arguments": .object([
						"id": .string(accessibleID.uuidString)
					]),
				])
			)
		)
		let getResult = try #require(
			try MCPTestSupport.responseObject(getResponse)["result"]?
				.objectValue
		)
		#expect(getResult["isError"]?.boolValue == false)
		let detail = try #require(getResult["structuredContent"]?.objectValue)
		#expect(detail["id"]?.stringValue == accessibleID.uuidString)
		#expect(detail["text"]?.stringValue == "Visible detail")
		let getText = try #require(
			getResult["content"]?.arrayValue?.first?.objectValue?["text"]?
				.stringValue
		)
		let decodedGet = try MCPJSONCoding.decode(
			MCPJSONValue.self,
			from: Data(getText.utf8)
		)
		#expect(decodedGet == getResult["structuredContent"])

		let recentResponse = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "tools/call",
				params: .object([
					"name": .string("list_recent_registers"),
					"arguments": .object(["limit": .integer(1)]),
				])
			)
		)
		let recentResult = try #require(
			try MCPTestSupport.responseObject(recentResponse)["result"]?
				.objectValue
		)
		#expect(recentResult["isError"]?.boolValue == false)
		let recentRegisters = try #require(
			recentResult["structuredContent"]?.objectValue?["registers"]?
				.arrayValue
		)
		#expect(recentRegisters.count == 1)
		#expect(
			recentRegisters[0].objectValue?["id"]?.stringValue
				== accessibleID.uuidString
		)

		func toolErrorResult(for id: UUID) async throws -> MCPJSONValue {
			let response = try await send(
				handler,
				MCPTestSupport.requestBody(
					id: .integer(3),
					method: "tools/call",
					params: .object([
						"name": .string("get_register"),
						"arguments": .object(["id": .string(id.uuidString)]),
					])
				)
			)
			return try #require(
				try MCPTestSupport.responseObject(response)["result"]
			)
		}
		let lockedResult = try await toolErrorResult(for: lockedID)
		let missingResult = try await toolErrorResult(for: missingID)
		#expect(lockedResult == missingResult)
		let lockedObject = try #require(lockedResult.objectValue)
		#expect(lockedObject["isError"]?.boolValue == true)
		#expect(lockedObject["structuredContent"] == nil)
		#expect(
			lockedObject["content"]?.arrayValue?.first?.objectValue?["text"]?
				.stringValue
				== "Register not found"
		)
	}
}
