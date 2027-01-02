import Foundation
import Testing

@testable import Put

extension MCPToolServiceTests {
	@Test func searchOrdersAcrossRegisterBinsByEntryTimeThenUUID() async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			order: 1,
			in: store
		)
		let lowID = UUID(uuidString: "20000000-0000-0000-0000-00000000000A")!
		let highID = UUID(uuidString: "20000000-0000-0000-0000-00000000000B")!
		_ = try MCPTestSupport.saveRegister(
			id: highID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: "Tie high",
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: lowID,
			boardID: work.id,
			text: "Tie low",
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		let middle = try MCPTestSupport.saveRegister(
			boardID: work.id,
			text: "Middle",
			entryTime: base.addingTimeInterval(15),
			in: store
		)
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess()
		)

		let result = try await service.callTool(
			name: "search_registers",
			arguments: [:]
		)
		let ids = try #require(result.objectValue?["registers"]?.arrayValue)
			.compactMap {
				$0.objectValue?["id"]?.stringValue
			}
		#expect(
			ids == [middle.id.uuidString, lowID.uuidString, highID.uuidString]
		)
	}

	@Test func searchValidatesArgumentsLimitsAndAccessibleFilter() async throws
	{
		let store = try MCPTestSupport.makeStore()
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 1,
			in: store
		)
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let service = PutMCPToolService(store: store, access: access)

		for index in 0..<25 {
			_ = try MCPTestSupport.saveRegister(
				boardID: RegisterBinIdentifiers.clipboardHistory,
				text: "Register \(index)",
				captureTime: base.addingTimeInterval(Double(index)),
				entryTime: base.addingTimeInterval(Double(index)),
				in: store
			)
		}
		let lockedRegister = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			text: "Locked Register",
			entryTime: base.addingTimeInterval(100),
			in: store
		)

		let defaultResult = try await service.callTool(
			name: "search_registers",
			arguments: [:]
		)
		#expect(
			defaultResult.objectValue?["registers"]?.arrayValue?.count == 20
		)
		let limited = try await service.callTool(
			name: "search_registers",
			arguments: ["limit": .integer(5)]
		)
		let limitedIDs = try #require(
			limited.objectValue?["registers"]?.arrayValue
		).compactMap {
			$0.objectValue?["id"]?.stringValue
		}
		#expect(limitedIDs.count == 5)
		#expect(!limitedIDs.contains(lockedRegister.id.uuidString))

		let kindFiltered = try await service.callTool(
			name: "search_registers",
			arguments: ["kind": .string("link")]
		)
		#expect(
			kindFiltered.objectValue?["registers"]?.arrayValue?.isEmpty == true
		)
		let boardFiltered = try await service.callTool(
			name: "search_registers",
			arguments: [
				"register_bin_id": .string(
					RegisterBinIdentifiers.clipboardHistory.uuidString
				)
			]
		)
		#expect(
			boardFiltered.objectValue?["registers"]?.arrayValue?.count == 20
		)

		func expectInvalidParams(_ arguments: [String: MCPJSONValue]) async {
			await #expect(throws: MCPToolServiceError.self) {
				try await service.callTool(
					name: "search_registers",
					arguments: arguments
				)
			}
		}
		await expectInvalidParams(["limit": .integer(0)])
		await expectInvalidParams(["limit": .integer(101)])
		await expectInvalidParams(["limit": .integer(-1)])
		await expectInvalidParams(["limit": .string("5")])
		await expectInvalidParams(["limit": .number(1.5)])
		await expectInvalidParams(["kind": .string("unknown")])
		await expectInvalidParams(["register_bin_id": .string("not-a-uuid")])
		await expectInvalidParams(["query": .integer(1)])
		await expectInvalidParams(["unexpected": .bool(true)])

		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "search_registers",
				arguments: ["register_bin_id": .string(locked.id.uuidString)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: unexpected"
			)
		) {
			try await service.callTool(
				name: "list_register_bins",
				arguments: ["unexpected": .bool(true)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams("Unknown tool: nope")
		) {
			try await service.callTool(name: "nope", arguments: [:])
		}
	}

	@Test func previewTruncatesAt500CharactersAndCountsFullPlainText()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let longText = String(repeating: "a", count: 600)
		_ = try MCPTestSupport.saveRegister(
			boardID: RegisterBinIdentifiers.clipboardHistory,
			text: longText,
			in: store
		)
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess()
		)
		let result = try await service.callTool(
			name: "search_registers",
			arguments: [:]
		)
		let summary = try #require(
			result.objectValue?["registers"]?.arrayValue?.first?.objectValue
		)
		let preview = try #require(summary["text_preview"]?.stringValue)
		#expect(preview.count == 500)
		#expect(summary["text_truncated"]?.boolValue == true)
		#expect(summary["character_count"]?.intValue == 600)
	}
}
