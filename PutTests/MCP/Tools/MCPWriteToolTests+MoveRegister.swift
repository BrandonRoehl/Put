import Foundation
import Testing

@testable import Put

extension MCPWriteToolTests {
	@Test
	func
		moveRegisterMovesToAccessibleRegisterBinPreservesCaptureRefreshesEntryAndNotifiesOnce()
		async
		throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .blue,
			order: 1,
			in: store
		)
		let existing = try MCPTestSupport.saveRegister(
			boardID: work.id,
			text: "Existing",
			entryTime: base.addingTimeInterval(5),
			in: store
		)
		let registerID = UUID(
			uuidString: "20000000-0000-0000-0000-0000000000A0"
		)!
		let captured = base.addingTimeInterval(2)
		_ = try MCPTestSupport.saveRegister(
			id: registerID,
			boardID: historyID,
			kind: .text,
			text: "Move me",
			sourceBundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: captured,
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		let moveDate = base.addingTimeInterval(100)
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
				"register_id": .string(registerID.uuidString),
				"register_bin_id": .string(work.id.uuidString),
			]
		)
		let summary = try #require(result.objectValue)
		#expect(summary["id"]?.stringValue == registerID.uuidString)
		#expect(summary["kind"]?.stringValue == "text")
		#expect(summary["text_preview"]?.stringValue == "Move me")
		#expect(summary["text_truncated"]?.boolValue == false)
		#expect(summary["character_count"]?.intValue == "Move me".count)
		let sourceApp = try #require(summary["source_app"]?.objectValue)
		#expect(sourceApp["bundle_id"]?.stringValue == "com.apple.Notes")
		#expect(sourceApp["name"]?.stringValue == "Notes")
		let registerBin = try #require(summary["registerBin"]?.objectValue)
		#expect(registerBin["id"]?.stringValue == work.id.uuidString)
		#expect(registerBin["name"]?.stringValue == "Work")
		#expect(registerBin["color"]?.stringValue == "blue")
		#expect(registerBin["is_clipboard_history"]?.boolValue == false)
		#expect(registerBin["register_count"]?.intValue == 2)
		#expect(date(from: summary["capture_time"]) == captured)
		#expect(date(from: summary["entry_time"]) == moveDate)
		#expect(refreshCount == 1)

		let canonical = try #require(try store.register(id: registerID))
		#expect(canonical.registerBinID == work.id)
		#expect(canonical.captureTime == captured)
		#expect(canonical.entryTime == moveDate)
		#expect(canonical.updatedAt == moveDate)
		#expect(
			try store.registers(onRegisterBin: work.id).map(\.id) == [
				registerID, existing.id,
			]
		)
		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(try store.registerCount(onRegisterBin: work.id) == 2)
	}

	@Test func moveRegisterToCurrentRegisterBinIsIdempotentAndNotifiesOnce()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .green,
			order: 1,
			in: store
		)
		let captured = base.addingTimeInterval(2)
		let entered = base.addingTimeInterval(10)
		let register = try MCPTestSupport.saveRegister(
			boardID: work.id,
			text: "Already here",
			captureTime: captured,
			entryTime: entered,
			in: store
		)
		let before = try #require(try store.register(id: register.id))
		var refreshCount = 0
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess(),
			now: { self.base.addingTimeInterval(500) },
			onStoreMutated: { refreshCount += 1 }
		)

		let result = try await service.callTool(
			name: "move_register",
			arguments: [
				"register_id": .string(register.id.uuidString),
				"register_bin_id": .string(work.id.uuidString),
			]
		)
		let summary = try #require(result.objectValue)
		#expect(summary["id"]?.stringValue == register.id.uuidString)
		#expect(date(from: summary["entry_time"]) == entered)
		#expect(date(from: summary["capture_time"]) == captured)
		let registerBin = try #require(summary["registerBin"]?.objectValue)
		#expect(registerBin["register_count"]?.intValue == 1)
		#expect(try store.register(id: register.id) == before)
		#expect(
			try store.registers(onRegisterBin: work.id).map(\.id) == [
				register.id
			]
		)
		#expect(refreshCount == 1)
	}
}
