import Foundation
import Testing

@testable import Put

extension MCPToolServiceTests {
	@Test func searchRegistersUsesPutSearchRulesAndSummaryContract()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .green,
			order: 1,
			in: store
		)
		let locked = try MCPTestSupport.saveBoard(
			name: "Locked",
			color: .red,
			order: 2,
			in: store
		)

		let textID = UUID(uuidString: "20000000-0000-0000-0000-000000000010")!
		let richID = UUID(uuidString: "20000000-0000-0000-0000-000000000020")!
		let linkID = UUID(uuidString: "20000000-0000-0000-0000-000000000030")!
		let fileID = UUID(uuidString: "20000000-0000-0000-0000-000000000040")!
		let imageID = UUID(uuidString: "20000000-0000-0000-0000-000000000050")!
		let secretFileBytes = "SECRET_FILE_BYTES_123"

		_ = try MCPTestSupport.saveRegister(
			id: textID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Café Notes",
			sourceBundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: base.addingTimeInterval(10),
			entryTime: base.addingTimeInterval(10),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: richID,
			boardID: work.id,
			kind: .richText,
			text: "Résumé rich",
			sourceAppName: "Pages",
			captureTime: base.addingTimeInterval(20),
			entryTime: base.addingTimeInterval(20),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: linkID,
			boardID: work.id,
			kind: .link,
			text: "https://example.com/Unique-Path?x=1",
			sourceBundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: base.addingTimeInterval(15),
			entryTime: base.addingTimeInterval(15),
			in: store
		)
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Report.pdf",
					originalPath: "/tmp/Report.pdf",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		_ = try MCPTestSupport.saveRegister(
			id: fileID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .files,
			text: "Report.pdf",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.fileURL,
							data: Data("file:///tmp/Report.pdf".utf8)
						)
					])
				])
			),
			localPayload: Data(secretFileBytes.utf8),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			captureTime: base.addingTimeInterval(5),
			entryTime: base.addingTimeInterval(5),
			in: store
		)
		let imageBytes = "SECRET_IMAGE_BYTES_456"
		_ = try MCPTestSupport.saveRegister(
			id: imageID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .image,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.png,
							data: Data(imageBytes.utf8)
						)
					])
				])
			),
			localPayload: Data(imageBytes.utf8),
			captureTime: base.addingTimeInterval(1),
			entryTime: base.addingTimeInterval(1),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			boardID: locked.id,
			kind: .text,
			text: "Café locked secret",
			sourceAppName: "LockedApp",
			captureTime: base.addingTimeInterval(30),
			entryTime: base.addingTimeInterval(30),
			in: store
		)

		let access = FakeRegisterBinAccess()
		access.lockedBoardIDs = [locked.id]
		let service = PutMCPToolService(store: store, access: access)

		func search(_ arguments: [String: MCPJSONValue]) async throws
			-> [MCPJSONValue]
		{
			let result = try await service.callTool(
				name: "search_registers",
				arguments: arguments
			)
			return try #require(result.objectValue?["registers"]?.arrayValue)
		}

		#expect(
			try await search(["query": .string("CAFE")]).compactMap {
				$0.objectValue?["id"]?.stringValue
			} == [textID.uuidString]
		)
		#expect(
			try await search(["query": .string("resume")]).compactMap {
				$0.objectValue?["id"]?.stringValue
			} == [richID.uuidString]
		)
		#expect(
			try await search(["query": .string("unique-path")]).compactMap {
				$0.objectValue?["id"]?.stringValue
			} == [linkID.uuidString]
		)
		#expect(
			try await search(["query": .string("report")]).compactMap {
				$0.objectValue?["id"]?.stringValue
			} == [fileID.uuidString]
		)
		#expect(
			try await search(["query": .string("safari")]).compactMap {
				$0.objectValue?["id"]?.stringValue
			} == [linkID.uuidString]
		)
		#expect(try await search(["query": .string("hiddenocr")]).isEmpty)

		let all = try await search([:])
		#expect(
			all.compactMap { $0.objectValue?["id"]?.stringValue } == [
				richID.uuidString,
				linkID.uuidString,
				textID.uuidString,
				fileID.uuidString,
				imageID.uuidString,
			]
		)
		let summary = try #require(all.first?.objectValue)
		#expect(summary["kind"]?.stringValue == "richText")
		#expect(summary["text_preview"]?.stringValue == "Résumé rich")
		#expect(summary["text_truncated"]?.boolValue == false)
		#expect(summary["character_count"]?.intValue == "Résumé rich".count)
		let sourceApp = try #require(summary["source_app"]?.objectValue)
		#expect(sourceApp["name"]?.stringValue == "Pages")
		#expect(sourceApp["bundle_id"]?.stringValue == nil)
		let registerBin = try #require(summary["registerBin"]?.objectValue)
		#expect(registerBin["id"]?.stringValue == work.id.uuidString)
		#expect(registerBin["name"]?.stringValue == "Work")
		#expect(registerBin["color"]?.stringValue == "green")
		#expect(registerBin["is_clipboard_history"]?.boolValue == false)
		#expect(registerBin["register_count"]?.intValue == 2)
		#expect(summary["capture_time"]?.stringValue != nil)
		#expect(summary["entry_time"]?.stringValue != nil)

		let json = String(
			decoding: try MCPJSONCoding.encode(try MCPJSONValue.array(all)),
			as: UTF8.self
		)
		#expect(!json.contains(secretFileBytes))
		#expect(!json.contains(imageBytes))
		#expect(!json.contains("localPayload"))
		#expect(!json.contains("snapshotPayload"))
		#expect(!json.contains("Café locked secret"))

		let imageSummary = try #require(
			all.first {
				$0.objectValue?["id"]?.stringValue == imageID.uuidString
			}?
			.objectValue
		)
		#expect(imageSummary["text_preview"]?.stringValue == "")
		#expect(imageSummary["character_count"]?.intValue == 0)
	}
}
