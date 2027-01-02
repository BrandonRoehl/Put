import Foundation
import Testing

@testable import Put

struct MCPJSONRPCHandlerTests {
	func makeHandler(
		store: SwiftDataPutStore? = nil,
		access: (any RegisterBinAccessProviding)? = nil
	) throws -> (MCPJSONRPCHandler, SwiftDataPutStore) {
		let store = try store ?? MCPTestSupport.makeStore()
		let service = PutMCPToolService(
			store: store,
			access: access ?? UnrestrictedRegisterBinAccess()
		)
		return (
			MCPJSONRPCHandler(toolService: service, appVersion: "9.9"), store
		)
	}

	func send(
		_ handler: MCPJSONRPCHandler,
		_ body: MCPJSONValue
	) async throws -> MCPHTTPResponse {
		await handler.handle(body: try MCPTestSupport.data(body))
	}

	@Test func initializeNegotiatesProtocolAndReturnsServerCapabilities()
		async throws
	{
		let (handler, _) = try makeHandler()
		for version in ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
		{
			let response = try await send(
				handler,
				MCPTestSupport.requestBody(
					id: .string("init"),
					method: "initialize",
					params: .object(["protocolVersion": .string(version)])
				)
			)
			#expect(response.statusCode == 200)
			#expect(response.headers["Content-Type"] == "application/json")
			let root = try MCPTestSupport.responseObject(response)
			#expect(root["jsonrpc"]?.stringValue == "2.0")
			#expect(root["id"]?.stringValue == "init")
			let result = try #require(root["result"]?.objectValue)
			#expect(result["protocolVersion"]?.stringValue == version)
			let capabilities = try #require(result["capabilities"]?.objectValue)
			#expect(capabilities["tools"]?.objectValue != nil)
			let serverInfo = try #require(result["serverInfo"]?.objectValue)
			#expect(serverInfo["name"]?.stringValue == "put")
			#expect(serverInfo["version"]?.stringValue == "9.9")
		}

		let unknownVersion = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "initialize",
				params: .object(["protocolVersion": .string("2099-01-01")])
			)
		)
		let unknownResult = try #require(
			try MCPTestSupport.responseObject(unknownVersion)["result"]?
				.objectValue
		)
		#expect(
			unknownResult["protocolVersion"]?.stringValue
				== MCPProtocolVersion.latest
		)

		let noVersion = try await send(
			handler,
			MCPTestSupport.requestBody(id: .integer(3), method: "initialize")
		)
		let noVersionResult = try #require(
			try MCPTestSupport.responseObject(noVersion)["result"]?.objectValue
		)
		#expect(
			noVersionResult["protocolVersion"]?.stringValue
				== MCPProtocolVersion.latest
		)

		let notification = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: nil,
				method: "notifications/initialized"
			)
		)
		#expect(notification.statusCode == 202)
		#expect(notification.body.isEmpty)

		let ping = try await send(
			handler,
			MCPTestSupport.requestBody(id: .integer(4), method: "ping")
		)
		#expect(ping.statusCode == 200)
		let pingResult = try #require(
			try MCPTestSupport.responseObject(ping)["result"]?.objectValue
		)
		#expect(pingResult.isEmpty)
	}

	@Test func toolsCallReturnsStructuredContentAndToolErrors() async throws {
		let store = try MCPTestSupport.makeStore()
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 1,
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Findable text",
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			text: "Hidden",
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let (handler, _) = try makeHandler(store: store, access: access)

		let success = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(1),
				method: "tools/call",
				params: .object([
					"name": .string("search_registers"),
					"arguments": .object(["query": .string("findable")]),
				])
			)
		)
		let result = try #require(
			try MCPTestSupport.responseObject(success)["result"]?.objectValue
		)
		#expect(result["isError"]?.boolValue == false)
		let content = try #require(result["content"]?.arrayValue)
		#expect(content.count == 1)
		#expect(content[0].objectValue?["type"]?.stringValue == "text")
		let textPayload = try #require(
			content[0].objectValue?["text"]?.stringValue
		)
		let decodedText = try MCPJSONCoding.decode(
			MCPJSONValue.self,
			from: Data(textPayload.utf8)
		)
		#expect(decodedText == result["structuredContent"])
		let registers = try #require(
			result["structuredContent"]?.objectValue?["registers"]?.arrayValue
		)
		#expect(registers.count == 1)

		let toolError = try await send(
			handler,
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "tools/call",
				params: .object([
					"name": .string("search_registers"),
					"arguments": .object([
						"register_bin_id": .string(locked.id.uuidString)
					]),
				])
			)
		)
		let errorResult = try #require(
			try MCPTestSupport.responseObject(toolError)["result"]?.objectValue
		)
		#expect(errorResult["isError"]?.boolValue == true)
		#expect(errorResult["structuredContent"] == nil)
		let errorContent = try #require(errorResult["content"]?.arrayValue)
		#expect(
			errorContent[0].objectValue?["text"]?.stringValue == "Bin not found"
		)
	}
}
