import Foundation
import Testing

@testable import Put

extension MCPWriteToolTests {
	@Test
	func
		moveRegisterRejectsInvalidMissingLockedTargetsAndSourcesWithoutRefresh()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let access = FakeRegisterBinAccess()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .blue,
			order: 1,
			in: store
		)
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			color: .red,
			order: 2,
			in: store
		)
		access.lockedBoardIDs.insert(locked.id)
		let movable = try MCPTestSupport.saveRegister(
			boardID: historyID,
			text: "Movable",
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		let lockedRegister = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			text: "Secret",
			entryTime: base.addingTimeInterval(20),
			in: store
		)
		let beforeMovable = try #require(try store.register(id: movable.id))
		let beforeLocked = try #require(
			try store.register(id: lockedRegister.id)
		)
		let moveDate = base.addingTimeInterval(100)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: access,
			now: { moveDate },
			onStoreMutated: { refreshCount += 1 }
		)

		await #expect(
			throws: MCPToolServiceError.invalidParams("register_id is required")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: ["register_bin_id": .string(work.id.uuidString)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"register_bin_id is required"
			)
		) {
			try await service.callTool(
				name: "move_register",
				arguments: ["register_id": .string(movable.id.uuidString)]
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
					"register_id": .string("not-a-uuid"),
					"register_bin_id": .string(work.id.uuidString),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"register_bin_id must be a valid UUID"
			)
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(movable.id.uuidString),
					"register_bin_id": .integer(1),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: extra"
			)
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(movable.id.uuidString),
					"register_bin_id": .string(work.id.uuidString),
					"extra": .bool(true),
				]
			)
		}

		let missingRegisterID = UUID()
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(missingRegisterID.uuidString),
					"register_bin_id": .string(work.id.uuidString),
				]
			)
		}
		let missingBoardID = UUID()
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(movable.id.uuidString),
					"register_bin_id": .string(missingBoardID.uuidString),
				]
			)
		}
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(movable.id.uuidString),
					"register_bin_id": .string(locked.id.uuidString),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(lockedRegister.id.uuidString),
					"register_bin_id": .string(work.id.uuidString),
				]
			)
		}
		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(lockedRegister.id.uuidString),
					"register_bin_id": .string(locked.id.uuidString),
				]
			)
		}

		#expect(try store.register(id: movable.id) == beforeMovable)
		#expect(try store.register(id: lockedRegister.id) == beforeLocked)
		#expect(try store.registers(onRegisterBin: work.id).isEmpty)
		#expect(refreshCount == 0)

		access.lockedBoardIDs.remove(locked.id)
		let moved = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(movable.id.uuidString),
				"register_bin_id": .string(locked.id.uuidString),
			]
		)
		#expect(moved.objectValue?["id"]?.stringValue == movable.id.uuidString)
		#expect(
			moved.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue
				== locked.id.uuidString
		)
		#expect(try store.register(id: movable.id)?.registerBinID == locked.id)
		#expect(refreshCount == 1)
	}
}
