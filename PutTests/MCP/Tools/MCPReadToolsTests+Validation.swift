import Foundation
import Testing

@testable import Put

extension MCPReadToolsTests {
	@Test func listRecentDefaultsTo20AndInvalidArgumentsDoNotMutateState()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		for index in 0..<25 {
			_ = try MCPTestSupport.saveRegister(
				boardID: RegisterBinIdentifiers.clipboardHistory,
				text: "Recent \(index)",
				captureTime: base.addingTimeInterval(Double(index)),
				entryTime: base.addingTimeInterval(Double(index)),
				in: store
			)
		}
		let before = try store.registers()
		let mcp = service(store: store)

		let defaultResult = try await mcp.callTool(
			name: MCPToolNames.listRecentRegisters,
			arguments: [:]
		)
		#expect(
			defaultResult.objectValue?["registers"]?.arrayValue?.count == 20
		)
		let maxResult = try await mcp.callTool(
			name: MCPToolNames.listRecentRegisters,
			arguments: ["limit": .integer(100)]
		)
		#expect(
			maxResult.objectValue?["registers"]?.arrayValue?.count == 25
		)

		func expectInvalidParams(
			tool: String,
			arguments: [String: MCPJSONValue]
		) async {
			await #expect(throws: MCPToolServiceError.self) {
				try await mcp.callTool(name: tool, arguments: arguments)
			}
		}
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["limit": .integer(0)]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["limit": .integer(101)]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["limit": .string("5")]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["limit": .number(1.5)]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["kind": .string("unknown")]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["register_bin_id": .string("not-a-uuid")]
		)
		await expectInvalidParams(
			tool: MCPToolNames.listRecentRegisters,
			arguments: ["query": .string("unexpected")]
		)
		await expectInvalidParams(
			tool: MCPToolNames.getRegister,
			arguments: [:]
		)
		await expectInvalidParams(
			tool: MCPToolNames.getRegister,
			arguments: ["id": .string("not-a-uuid")]
		)
		await expectInvalidParams(
			tool: MCPToolNames.getRegister,
			arguments: [
				"id": .string(
					RegisterBinIdentifiers.clipboardHistory.uuidString
				),
				"unexpected": .bool(true),
			]
		)
		#expect(try store.registers() == before)
	}
}
