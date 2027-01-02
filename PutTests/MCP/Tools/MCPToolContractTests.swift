import Foundation
import Testing

@testable import Put

struct MCPToolContractTests {
	let base = MCPTestSupport.base
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		try MCPTestSupport.makeStore()
	}

	func snapshotJSON(_ snapshot: PasteboardSnapshot) throws -> Data {
		try JSONEncoder().encode(snapshot)
	}

	func iso8601(_ date: Date) -> String {
		let formatter = ISO8601DateFormatter()
		formatter.formatOptions = [
			.withInternetDateTime, .withFractionalSeconds,
		]
		return formatter.string(from: date)
	}

	@Test func listRecentRegistersOrdersFiltersAndValidates() async throws {
		let store = try makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			order: 1,
			in: store
		)
		let old = try MCPTestSupport.saveRegister(
			boardID: historyID,
			kind: .text,
			text: "Old",
			entryTime: base.addingTimeInterval(1),
			in: store
		)
		let link = try MCPTestSupport.saveRegister(
			boardID: work.id,
			kind: .link,
			text: "https://example.com",
			entryTime: base.addingTimeInterval(2),
			in: store
		)
		let newest = try MCPTestSupport.saveRegister(
			boardID: historyID,
			kind: .text,
			text: "Newest",
			entryTime: base.addingTimeInterval(100),
			in: store
		)
		for index in 0..<25 {
			_ = try MCPTestSupport.saveRegister(
				boardID: work.id,
				kind: .text,
				text: "Extra \(index)",
				entryTime: base.addingTimeInterval(Double(10 + index)),
				in: store
			)
		}
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess()
		)

		func ids(_ arguments: [String: MCPJSONValue]) async throws -> [String] {
			let result = try await service.callTool(
				name: "list_recent_registers",
				arguments: arguments
			)
			return try #require(result.objectValue?["registers"]?.arrayValue)
				.compactMap {
					$0.objectValue?["id"]?.stringValue
				}
		}

		let limited = try await ids(["limit": .integer(3)])
		#expect(limited.count == 3)
		#expect(limited[0] == newest.id.uuidString)
		#expect(limited[1] != old.id.uuidString)
		#expect(limited[2] != old.id.uuidString)
		#expect(!limited.contains(old.id.uuidString))
		#expect(!limited.contains(link.id.uuidString))

		let filteredBoard = try await ids([
			"register_bin_id": .string(historyID.uuidString),
			"limit": .integer(10),
		])
		#expect(filteredBoard == [newest.id.uuidString, old.id.uuidString])

		let filteredKind = try await ids(["kind": .string("link")])
		#expect(filteredKind == [link.id.uuidString])

		let all = try await ids(["limit": .integer(100)])
		#expect(all.count == 28)
		#expect(all.first == newest.id.uuidString)

		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"limit must be between 1 and 100"
			)
		) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["limit": .integer(0)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"limit must be between 1 and 100"
			)
		) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["limit": .integer(101)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"kind must be one of: text, richText, link, image, files"
			)
		) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["kind": .string("unknown")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"register_bin_id must be a valid UUID"
			)
		) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["register_bin_id": .string("nope")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: query"
			)
		) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["query": .string("not allowed")]
			)
		}
		await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
			try await service.callTool(
				name: "list_recent_registers",
				arguments: ["register_bin_id": .string(UUID().uuidString)]
			)
		}
	}
}
