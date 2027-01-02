import Foundation
import Testing

@testable import Put

struct MCPToolServiceTests {
	let base = MCPTestSupport.base

	@Test func listRegisterBinsReturnsAccessibleBoardsInOrderWithCounts()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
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
		_ = try MCPTestSupport.saveRegister(
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "History one",
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "History two",
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: work.id,
			text: "Work one",
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			text: "Locked one",
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let service = PutMCPToolService(store: store, access: access)

		let result = try await service.callTool(
			name: "list_register_bins",
			arguments: [:]
		)
		let boards = try #require(
			result.objectValue?["registerBins"]?.arrayValue
		)
		#expect(boards.count == 2)
		let first = try #require(boards.first?.objectValue)
		#expect(
			first["id"]?.stringValue
				== RegisterBinIdentifiers.clipboardHistory.uuidString
		)
		#expect(first["name"]?.stringValue == "Clipboard History")
		#expect(first["color"]?.stringValue == "gray")
		#expect(first["is_clipboard_history"]?.boolValue == true)
		#expect(first["register_count"]?.intValue == 2)
		let second = try #require(boards.last?.objectValue)
		#expect(second["id"]?.stringValue == work.id.uuidString)
		#expect(second["name"]?.stringValue == "Work")
		#expect(second["color"]?.stringValue == "blue")
		#expect(second["is_clipboard_history"]?.boolValue == false)
		#expect(second["register_count"]?.intValue == 1)
		#expect(
			!boards.contains {
				$0.objectValue?["id"]?.stringValue == locked.id.uuidString
			}
		)
	}

	@Test func storageFailureReturnsConciseToolError() async throws {
		let store = try MCPTestSupport.makeStore()
		let failing = FailingMCPQueryStore(base: store)
		let service = PutMCPToolService(
			store: failing,
			access: UnrestrictedRegisterBinAccess()
		)
		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(
				name: "list_register_bins",
				arguments: [:]
			)
		}
		await #expect(throws: MCPToolServiceError.toolError("Storage failure"))
		{
			try await service.callTool(name: "search_registers", arguments: [:])
		}
	}
}
