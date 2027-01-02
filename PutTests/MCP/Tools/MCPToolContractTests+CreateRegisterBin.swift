import Foundation
import Testing

@testable import Put

extension MCPToolContractTests {
	@Test func createRegisterBinValidatesTrimsDefaultsColorAndRefreshes()
		async throws
	{
		let store = try makeStore()
		let timestamp = base.addingTimeInterval(99)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { timestamp },
			onStoreMutated: { refreshCount += 1 }
		)

		let defaultResult = try await service.callTool(
			name: "create_register_bin",
			arguments: ["name": .string("  New Board  ")]
		)
		let summary = try #require(defaultResult.objectValue)
		let boardID = try #require(
			summary["id"]?.stringValue.flatMap(UUID.init(uuidString:))
		)
		#expect(summary["name"]?.stringValue == "New Board")
		#expect(summary["color"]?.stringValue == "gray")
		#expect(summary["is_clipboard_history"]?.boolValue == false)
		#expect(summary["register_count"]?.intValue == 0)
		#expect(refreshCount == 1)
		let saved = try #require(try store.registerBin(id: boardID))
		#expect(saved.name == "New Board")
		#expect(saved.color == .gray)
		#expect(saved.updatedAt == timestamp)

		let colored = try await service.callTool(
			name: "create_register_bin",
			arguments: [
				"name": .string("Blue Board"),
				"color": .string("blue"),
			]
		)
		#expect(colored.objectValue?["color"]?.stringValue == "blue")
		#expect(refreshCount == 2)

		let boardsBefore = try store.registerBins().count
		await #expect(
			throws: MCPToolServiceError.toolError("Name cannot be blank")
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("   ")]
			)
		}
		#expect(refreshCount == 2)
		#expect(try store.registerBins().count == boardsBefore)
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
				arguments: ["name": .string("Board"), "color": .string("teal")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: extra"
			)
		) {
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("Board"), "extra": .bool(true)]
			)
		}

		store.injectedSaveFailure = PutStoreError.invalidHistoryCapacity(0)
		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(
				name: "create_register_bin",
				arguments: ["name": .string("Failing Board")]
			)
		}
		#expect(refreshCount == 2)
		#expect(try store.registerBins().count == boardsBefore)
		#expect(
			try store.registerBins().allSatisfy { $0.name != "Failing Board" }
		)
	}
}
