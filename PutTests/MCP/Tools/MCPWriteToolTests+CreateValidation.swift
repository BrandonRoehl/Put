import Foundation
import Testing

@testable import Put

extension MCPWriteToolTests {
	@Test
	func
		createRegisterBinRejectsBlankNameAndInvalidArgumentsWithoutMutationOrRefresh()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			onStoreMutated: { refreshCount += 1 }
		)
		let before = try store.registerBins()

		await #expect(
			throws: MCPToolServiceError.toolError("Name cannot be blank")
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.toolError("Name cannot be blank")
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("  \n\t ")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams("name is required")
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: [:]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams("name must be a string")
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .integer(1)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"color must be one of: red, orange, yellow, green, blue, purple, pink, gray"
			)
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: [
					"name": .string("Work"),
					"color": .string("teal"),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"color must be one of: red, orange, yellow, green, blue, purple, pink, gray"
			)
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: [
					"name": .string("Work"),
					"color": .integer(3),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: extra"
			)
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: [
					"name": .string("Work"),
					"extra": .bool(true),
				]
			)
		}

		#expect(try store.registerBins() == before)
		#expect(refreshCount == 0)
	}
}
