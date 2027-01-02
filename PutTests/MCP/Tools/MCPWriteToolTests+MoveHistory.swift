import Foundation
import Testing

@testable import Put

extension MCPWriteToolTests {
	@Test
	func
		moveRegisterIntoClipboardHistoryAppliesCapacityEvictionAndReturnsUpdatedCount()
		async
		throws
	{
		let store = try MCPTestSupport.makeStore()
		let custom = try MCPTestSupport.saveBoard(
			name: "Custom",
			color: .orange,
			order: 1,
			in: store
		)
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let oldest = try MCPTestSupport.saveRegister(
			boardID: historyID,
			text: "Oldest",
			entryTime: base,
			in: store
		)
		let newer = try MCPTestSupport.saveRegister(
			boardID: historyID,
			text: "Newer",
			entryTime: base.addingTimeInterval(1),
			in: store
		)
		let movingID = UUID()
		let captured = base.addingTimeInterval(0.5)
		_ = try MCPTestSupport.saveRegister(
			id: movingID,
			boardID: custom.id,
			text: "Moving",
			captureTime: captured,
			entryTime: base.addingTimeInterval(50),
			in: store
		)
		let moveDate = base.addingTimeInterval(500)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { moveDate },
			onStoreMutated: { refreshCount += 1 }
		)

		let result = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(movingID.uuidString),
				"register_bin_id": .string(historyID.uuidString),
			]
		)
		let summary = try #require(result.objectValue)
		#expect(summary["id"]?.stringValue == movingID.uuidString)
		#expect(date(from: summary["entry_time"]) == moveDate)
		#expect(date(from: summary["capture_time"]) == captured)
		let registerBin = try #require(summary["registerBin"]?.objectValue)
		#expect(registerBin["id"]?.stringValue == historyID.uuidString)
		#expect(registerBin["is_clipboard_history"]?.boolValue == true)
		#expect(registerBin["register_count"]?.intValue == 2)
		#expect(refreshCount == 1)

		let history = try store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [movingID, newer.id])
		#expect(history.first?.captureTime == captured)
		#expect(history.first?.entryTime == moveDate)
		#expect(try store.register(id: oldest.id) == nil)
		#expect(try store.registers(onRegisterBin: custom.id).isEmpty)
	}

	@Test
	func moveRegisterStorageFailureReturnsToolErrorRollsBackAndNotifiesNothing()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .purple,
			order: 1,
			in: store
		)
		let registerID = UUID()
		let captured = base.addingTimeInterval(1)
		_ = try MCPTestSupport.saveRegister(
			id: registerID,
			boardID: historyID,
			text: "Unmovable",
			captureTime: captured,
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		let before = try #require(try store.register(id: registerID))
		let destinationBefore = try store.registers(onRegisterBin: work.id)
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { self.base.addingTimeInterval(100) },
			onStoreMutated: { refreshCount += 1 }
		)
		store.injectedSaveFailure = MCPWriteTestError.saveFailed

		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(
				name: "move_register",
				arguments: [
					"register_id": .string(registerID.uuidString),
					"register_bin_id": .string(work.id.uuidString),
				]
			)
		}

		#expect(try store.register(id: registerID) == before)
		#expect(
			try store.registers(onRegisterBin: work.id) == destinationBefore
		)
		#expect(try store.clipboardHistoryRegisters().map(\.id) == [registerID])
		#expect(refreshCount == 0)
	}
}
