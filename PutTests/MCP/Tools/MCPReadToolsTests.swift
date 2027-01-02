import Foundation
import Testing

@testable import Put

struct MCPReadToolsTests {
	let base = MCPTestSupport.base

	func service(
		store: any PutStore,
		access: any RegisterBinAccessProviding = UnrestrictedRegisterBinAccess()
	) -> PutMCPToolService {
		PutMCPToolService(store: store, access: access)
	}

	func getRegister(
		_ id: UUID,
		service: PutMCPToolService
	) async throws -> [String: MCPJSONValue] {
		let result = try await service.callTool(
			name: MCPToolNames.getRegister,
			arguments: ["id": .string(id.uuidString)]
		)
		return try #require(result.objectValue)
	}

	func parseISO(_ value: MCPJSONValue?) -> Date? {
		guard let string = value?.stringValue else { return nil }
		let formatter = ISO8601DateFormatter()
		formatter.formatOptions = [
			.withInternetDateTime, .withFractionalSeconds,
		]
		return formatter.date(from: string)
	}

	@Test func getRegisterReturnsFullFieldsForAccessibleRegister() async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .green,
			order: 1,
			in: store
		)
		let id = UUID(uuidString: "30000000-0000-0000-0000-000000000001")!
		_ = try MCPTestSupport.saveRegister(
			id: id,
			boardID: work.id,
			kind: .text,
			text: "Full text line 1\nline 2",
			sourceBundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: base.addingTimeInterval(10),
			entryTime: base.addingTimeInterval(20),
			in: store
		)

		let detail = try await getRegister(id, service: service(store: store))
		#expect(
			Set(detail.keys) == [
				"id", "kind", "text", "urls", "file_names", "source_app",
				"registerBin",
				"capture_time", "entry_time", "is_local_only", "has_image_data",
				"has_file_data",
			]
		)
		#expect(detail["id"]?.stringValue == id.uuidString)
		#expect(detail["kind"]?.stringValue == "text")
		#expect(detail["text"]?.stringValue == "Full text line 1\nline 2")
		#expect(detail["urls"]?.arrayValue?.isEmpty == true)
		#expect(detail["file_names"]?.arrayValue?.isEmpty == true)
		let sourceApp = try #require(detail["source_app"]?.objectValue)
		#expect(sourceApp["bundle_id"]?.stringValue == "com.apple.Notes")
		#expect(sourceApp["name"]?.stringValue == "Notes")
		let registerBin = try #require(detail["registerBin"]?.objectValue)
		#expect(registerBin["id"]?.stringValue == work.id.uuidString)
		#expect(registerBin["name"]?.stringValue == "Work")
		#expect(registerBin["color"]?.stringValue == "green")
		#expect(registerBin["is_clipboard_history"]?.boolValue == false)
		#expect(registerBin["register_count"]?.intValue == 1)
		#expect(parseISO(detail["capture_time"]) == base.addingTimeInterval(10))
		#expect(parseISO(detail["entry_time"]) == base.addingTimeInterval(20))
		#expect(detail["is_local_only"]?.boolValue == false)
		#expect(detail["has_image_data"]?.boolValue == false)
		#expect(detail["has_file_data"]?.boolValue == false)
	}

	@Test func getRegisterMissingAndLockedReturnIdenticalNotFoundError()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			order: 1,
			in: store
		)
		let lockedID = UUID(uuidString: "30000000-0000-0000-0000-000000000050")!
		_ = try MCPTestSupport.saveRegister(
			id: lockedID,
			boardID: locked.id,
			text: "Locked Secret",
			in: store
		)
		let missingID = UUID(
			uuidString: "30000000-0000-0000-0000-00000000FFFF"
		)!
		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let mcp = service(store: store, access: access)

		func notFoundError(for id: UUID) async -> MCPToolServiceError? {
			do {
				_ = try await mcp.callTool(
					name: MCPToolNames.getRegister,
					arguments: ["id": .string(id.uuidString)]
				)
				return nil
			} catch let error as MCPToolServiceError {
				return error
			} catch {
				return nil
			}
		}

		let missingError = try #require(await notFoundError(for: missingID))
		let lockedError = try #require(await notFoundError(for: lockedID))
		#expect(missingError == .toolError("Register not found"))
		#expect(lockedError == missingError)
	}
}
