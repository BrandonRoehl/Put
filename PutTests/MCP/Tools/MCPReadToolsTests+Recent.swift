import Foundation
import Testing

@testable import Put

extension MCPReadToolsTests {
	@Test func listRecentRegistersOrdersFiltersLimitsAndExcludesLocked()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			order: 1,
			in: store
		)
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 2,
			in: store
		)
		let highID = UUID(uuidString: "30000000-0000-0000-0000-00000000000B")!
		let lowID = UUID(uuidString: "30000000-0000-0000-0000-00000000000A")!
		let linkID = UUID(uuidString: "30000000-0000-0000-0000-000000000020")!
		let secret = "SECRET_RECENT_FILE_BYTES"

		_ = try MCPTestSupport.saveRegister(
			id: highID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Tie high",
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: lowID,
			boardID: work.id,
			kind: .text,
			text: "Tie low",
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: linkID,
			boardID: work.id,
			kind: .link,
			text: "https://example.com/recent",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.fileURL,
							data: Data("file:///tmp/Recent.pdf".utf8)
						)
					])
				])
			),
			localPayload: Data(secret.utf8),
			entryTime: base.addingTimeInterval(20),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			kind: .text,
			text: "Locked newest",
			entryTime: base.addingTimeInterval(100),
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let mcp = service(store: store, access: access)

		func recent(_ arguments: [String: MCPJSONValue]) async throws
			-> [MCPJSONValue]
		{
			let result = try await mcp.callTool(
				name: MCPToolNames.listRecentRegisters,
				arguments: arguments
			)
			return try #require(result.objectValue?["registers"]?.arrayValue)
		}
		func ids(_ values: [MCPJSONValue]) -> [String] {
			values.compactMap { $0.objectValue?["id"]?.stringValue }
		}

		let all = try await recent([:])
		#expect(
			ids(all) == [
				linkID.uuidString, lowID.uuidString, highID.uuidString,
			]
		)
		let firstSummary = try #require(all.first?.objectValue)
		#expect(firstSummary["kind"]?.stringValue == "link")
		#expect(
			firstSummary["text_preview"]?.stringValue
				== "https://example.com/recent"
		)
		#expect(firstSummary["source_app"]?.objectValue != nil)
		#expect(
			firstSummary["registerBin"]?.objectValue?["id"]?.stringValue
				== work.id.uuidString
		)
		#expect(firstSummary["capture_time"] != nil)
		#expect(firstSummary["entry_time"] != nil)
		let json = String(
			decoding: try MCPJSONCoding.encode(MCPJSONValue.array(all)),
			as: UTF8.self
		)
		#expect(!json.contains(secret))
		#expect(!json.contains("Locked newest"))

		#expect(
			ids(
				try await recent([
					"register_bin_id": .string(work.id.uuidString)
				])
			) == [
				linkID.uuidString, lowID.uuidString,
			]
		)
		#expect(
			ids(try await recent(["kind": .string("text")])) == [
				lowID.uuidString, highID.uuidString,
			]
		)
		#expect(
			ids(try await recent(["kind": .string("link")])) == [
				linkID.uuidString
			]
		)
		#expect(
			ids(try await recent(["limit": .integer(1)])) == [linkID.uuidString]
		)
		#expect(
			ids(try await recent(["limit": .integer(2)])) == [
				linkID.uuidString, lowID.uuidString,
			]
		)
		#expect(
			ids(
				try await recent([
					"register_bin_id": .string(work.id.uuidString),
					"kind": .string("text"),
					"limit": .integer(1),
				])
			) == [lowID.uuidString]
		)

		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await mcp.callTool(
				name: MCPToolNames.listRecentRegisters,
				arguments: ["register_bin_id": .string(locked.id.uuidString)]
			)
		}
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await mcp.callTool(
				name: MCPToolNames.listRecentRegisters,
				arguments: ["register_bin_id": .string(UUID().uuidString)]
			)
		}
	}
}
