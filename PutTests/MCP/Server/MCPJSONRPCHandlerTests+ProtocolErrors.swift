import Foundation
import Testing

@testable import Put

extension MCPJSONRPCHandlerTests {
	@Test func malformedAndInvalidMessagesReturnStandardJSONRPCErrors()
		async throws
	{
		let (handler, _) = try makeHandler()

		let malformed = await handler.handle(body: Data("{not json".utf8))
		#expect(malformed.statusCode == 400)
		let malformedRoot = try MCPTestSupport.responseObject(malformed)
		#expect(malformedRoot["id"] == .null)
		let malformedError = try #require(malformedRoot["error"]?.objectValue)
		#expect(malformedError["code"]?.intValue == -32700)

		let emptyBatch = try await send(handler, .array([]))
		#expect(emptyBatch.statusCode == 400)
		let emptyBatchError = try #require(
			try MCPTestSupport.responseObject(emptyBatch)["error"]?.objectValue
		)
		#expect(emptyBatchError["code"]?.intValue == -32600)

		let invalidRequest = try await send(
			handler,
			.object(["jsonrpc": .string("1.0")])
		)
		#expect(invalidRequest.statusCode == 200)
		let invalidError = try #require(
			try MCPTestSupport.responseObject(invalidRequest)["error"]?
				.objectValue
		)
		#expect(invalidError["code"]?.intValue == -32600)

		let unknownMethod = try await send(
			handler,
			MCPTestSupport.requestBody(id: .integer(7), method: "no/such")
		)
		#expect(unknownMethod.statusCode == 200)
		let unknownRoot = try MCPTestSupport.responseObject(unknownMethod)
		#expect(unknownRoot["id"]?.intValue == 7)
		let unknownError = try #require(unknownRoot["error"]?.objectValue)
		#expect(unknownError["code"]?.intValue == -32601)

		let invalidParamsCases: [MCPJSONValue] = [
			MCPTestSupport.requestBody(
				id: .integer(1),
				method: "initialize",
				params: .array([])
			),
			MCPTestSupport.requestBody(
				id: .integer(2),
				method: "initialize",
				params: .object(["protocolVersion": .integer(1)])
			),
			MCPTestSupport.requestBody(id: .integer(3), method: "tools/call"),
			MCPTestSupport.requestBody(
				id: .integer(4),
				method: "tools/call",
				params: .object(["arguments": .object([:])])
			),
			MCPTestSupport.requestBody(
				id: .integer(5),
				method: "tools/call",
				params: .object([
					"name": .string("nope"),
					"arguments": .object([:]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(6),
				method: "tools/call",
				params: .object([
					"name": .string("list_register_bins"),
					"arguments": .array([]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(7),
				method: "tools/call",
				params: .object([
					"name": .string("search_registers"),
					"arguments": .object(["limit": .integer(0)]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(8),
				method: "tools/call",
				params: .object([
					"name": .string("search_registers"),
					"arguments": .object(["limit": .integer(101)]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(9),
				method: "tools/call",
				params: .object([
					"name": .string("get_register"),
					"arguments": .object([:]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(10),
				method: "tools/call",
				params: .object([
					"name": .string("get_register"),
					"arguments": .object(["id": .string("not-a-uuid")]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(11),
				method: "tools/call",
				params: .object([
					"name": .string("list_recent_registers"),
					"arguments": .object(["limit": .integer(0)]),
				])
			),
			MCPTestSupport.requestBody(
				id: .integer(12),
				method: "tools/call",
				params: .object([
					"name": .string("list_recent_registers"),
					"arguments": .object(["limit": .integer(101)]),
				])
			),
		]
		for body in invalidParamsCases {
			let response = try await send(handler, body)
			#expect(response.statusCode == 200)
			let error = try #require(
				try MCPTestSupport.responseObject(response)["error"]?
					.objectValue
			)
			#expect(error["code"]?.intValue == -32602)
		}

		let unknownNotification = try await send(
			handler,
			MCPTestSupport.requestBody(id: nil, method: "unknown/notification")
		)
		#expect(unknownNotification.statusCode == 202)
		#expect(unknownNotification.body.isEmpty)

		let batch = try await send(
			handler,
			.array([
				MCPTestSupport.requestBody(id: .integer(9), method: "ping"),
				MCPTestSupport.requestBody(
					id: nil,
					method: "notifications/initialized"
				),
			])
		)
		#expect(batch.statusCode == 200)
		let batchResponses = try #require(
			try MCPTestSupport.decode(batch).arrayValue
		)
		#expect(batchResponses.count == 1)
		#expect(batchResponses[0].objectValue?["id"]?.intValue == 9)
	}
}
