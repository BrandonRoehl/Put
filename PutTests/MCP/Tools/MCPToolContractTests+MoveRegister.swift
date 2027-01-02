import Foundation
import Testing

@testable import Put

extension MCPToolContractTests {
	@Test func moveRegisterUsesCanonicalMoveIsIdempotentAndRefreshes()
		async throws
	{
		let store = try makeStore()
		let source = try MCPTestSupport.saveBoard(
			name: "Source",
			order: 1,
			in: store
		)
		let destination = try MCPTestSupport.saveBoard(
			name: "Destination",
			order: 2,
			in: store
		)
		let capture = base.addingTimeInterval(10)
		let originalEntry = base.addingTimeInterval(20)
		let register = try MCPTestSupport.saveRegister(
			boardID: source.id,
			text: "Movable",
			captureTime: capture,
			entryTime: originalEntry,
			in: store
		)
		let moveTime = base.addingTimeInterval(100)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { moveTime },
			onStoreMutated: { refreshCount += 1 }
		)

		let movedResult = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(register.id.uuidString),
				"register_bin_id": .string(destination.id.uuidString),
			]
		)
		let movedSummary = try #require(movedResult.objectValue)
		#expect(movedSummary["id"]?.stringValue == register.id.uuidString)
		#expect(movedSummary["kind"]?.stringValue == "text")
		#expect(movedSummary["text_preview"]?.stringValue == "Movable")
		let movedBoard = try #require(movedSummary["registerBin"]?.objectValue)
		#expect(movedBoard["id"]?.stringValue == destination.id.uuidString)
		#expect(movedBoard["name"]?.stringValue == "Destination")
		#expect(movedBoard["register_count"]?.intValue == 1)
		#expect(refreshCount == 1)
		let stored = try #require(try store.register(id: register.id))
		#expect(stored.registerBinID == destination.id)
		#expect(stored.captureTime == capture)
		#expect(stored.entryTime == moveTime)
		#expect(try store.registerCount(onRegisterBin: source.id) == 0)

		let idempotent = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(register.id.uuidString),
				"register_bin_id": .string(destination.id.uuidString),
			]
		)
		#expect(
			idempotent.objectValue?["registerBin"]?.objectValue?["id"]?
				.stringValue == destination.id.uuidString
		)
		#expect(refreshCount == 2)
		let afterIdempotent = try #require(try store.register(id: register.id))
		#expect(afterIdempotent.registerBinID == destination.id)
		#expect(afterIdempotent.entryTime == moveTime)
		#expect(afterIdempotent.captureTime == capture)

		await #expect(
			throws: MCPToolServiceError.invalidParams("register_id is required")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_bin_id": .string(destination.id.uuidString)
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"register_bin_id is required"
			)
		) {
			try await service.callTool(
				name: "move_register",
				arguments: ["register_id": .string(register.id.uuidString)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"register_id must be a valid UUID"
			)
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string("bad"),
					"register_bin_id": .string(destination.id.uuidString),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(UUID().uuidString),
					"register_bin_id": .string(destination.id.uuidString),
				]
			)
		}
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(register.id.uuidString),
					"register_bin_id": .string(UUID().uuidString),
				]
			)
		}

		store.injectedSaveFailure = PutStoreError.invalidHistoryCapacity(0)
		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(register.id.uuidString),
					"register_bin_id": .string(source.id.uuidString),
				]
			)
		}
		#expect(refreshCount == 2)
		#expect(
			try store.register(id: register.id)?.registerBinID == destination.id
		)
	}
}
