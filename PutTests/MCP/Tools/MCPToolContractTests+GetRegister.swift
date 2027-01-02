import Foundation
import Testing

@testable import Put

extension MCPToolContractTests {
	@Test func getRegisterReturnsFullFieldsWithoutBinaryContent() async throws {
		let store = try makeStore()
		let work = try MCPTestSupport.saveBoard(
			name: "Work",
			color: .blue,
			order: 1,
			in: store
		)
		let capture = base.addingTimeInterval(12)
		let entry = base.addingTimeInterval(24)
		let textID = UUID()
		_ = try MCPTestSupport.saveRegister(
			id: textID,
			boardID: work.id,
			kind: .text,
			text: "Full text content for MCP",
			sourceBundleID: "com.apple.TextEdit",
			sourceAppName: "TextEdit",
			captureTime: capture,
			entryTime: entry,
			in: store
		)
		let secretImage = "SECRET_IMAGE_BYTES_CONTRACT"
		let imageID = UUID()
		_ = try MCPTestSupport.saveRegister(
			id: imageID,
			boardID: historyID,
			kind: .image,
			snapshotPayload: try snapshotJSON(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.png,
							data: Data(secretImage.utf8)
						)
					])
				])
			),
			localPayload: Data(secretImage.utf8),
			captureTime: base,
			entryTime: base,
			in: store
		)
		let secretFile = "SECRET_FILE_BYTES_CONTRACT"
		let fileID = UUID()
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
			boardID: historyID,
			kind: .files,
			text: "Report.pdf",
			snapshotPayload: try snapshotJSON(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.fileURL,
							data: Data("file:///tmp/Report.pdf".utf8)
						)
					])
				])
			),
			localPayload: Data(secretFile.utf8),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			captureTime: base,
			entryTime: base,
			in: store
		)
		let link = "https://example.com/Unique-Path?x=1"
		let linkID = UUID()
		_ = try MCPTestSupport.saveRegister(
			id: linkID,
			boardID: work.id,
			kind: .link,
			text: link,
			sourceBundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			snapshotPayload: try snapshotJSON(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data(link.utf8)
						)
					])
				])
			),
			captureTime: capture,
			entryTime: entry,
			in: store
		)
		let service = PutMCPToolService(
			store: store,
			access: UnrestrictedRegisterBinAccess()
		)

		let textResult = try await service.callTool(
			name: "get_register",
			arguments: ["id": .string(textID.uuidString)]
		)
		let textDetail = try #require(textResult.objectValue)
		#expect(textDetail["id"]?.stringValue == textID.uuidString)
		#expect(textDetail["kind"]?.stringValue == "text")
		#expect(textDetail["text"]?.stringValue == "Full text content for MCP")
		#expect(textDetail["urls"]?.arrayValue?.isEmpty == true)
		#expect(textDetail["file_names"]?.arrayValue?.isEmpty == true)
		let sourceApp = try #require(textDetail["source_app"]?.objectValue)
		#expect(sourceApp["bundle_id"]?.stringValue == "com.apple.TextEdit")
		#expect(sourceApp["name"]?.stringValue == "TextEdit")
		let registerBin = try #require(textDetail["registerBin"]?.objectValue)
		#expect(registerBin["id"]?.stringValue == work.id.uuidString)
		#expect(registerBin["name"]?.stringValue == "Work")
		#expect(registerBin["color"]?.stringValue == "blue")
		#expect(registerBin["register_count"]?.intValue == 2)
		#expect(textDetail["capture_time"]?.stringValue == iso8601(capture))
		#expect(textDetail["entry_time"]?.stringValue == iso8601(entry))
		#expect(textDetail["is_local_only"]?.boolValue == false)
		#expect(textDetail["has_image_data"]?.boolValue == false)
		#expect(textDetail["has_file_data"]?.boolValue == false)

		let linkDetail = try #require(
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(linkID.uuidString)]
			).objectValue
		)
		#expect(
			linkDetail["urls"]?.arrayValue?.compactMap(\.stringValue) == [link]
		)
		#expect(linkDetail["file_names"]?.arrayValue?.isEmpty == true)
		#expect(linkDetail["is_local_only"]?.boolValue == false)

		let imageDetail = try #require(
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(imageID.uuidString)]
			).objectValue
		)
		#expect(imageDetail["text"]?.stringValue == "")
		#expect(imageDetail["is_local_only"]?.boolValue == true)
		#expect(imageDetail["has_image_data"]?.boolValue == true)
		#expect(imageDetail["has_file_data"]?.boolValue == false)
		let imageJSON = String(
			decoding: try MCPJSONCoding.encode(
				MCPJSONValue.object(imageDetail)
			),
			as: UTF8.self
		)
		#expect(!imageJSON.contains(secretImage))
		#expect(!imageJSON.contains("localPayload"))
		#expect(!imageJSON.contains("snapshotPayload"))

		let fileDetail = try #require(
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(fileID.uuidString)]
			).objectValue
		)
		#expect(fileDetail["text"]?.stringValue == "Report.pdf")
		#expect(
			fileDetail["file_names"]?.arrayValue?.compactMap(\.stringValue) == [
				"Report.pdf"
			]
		)
		#expect(fileDetail["urls"]?.arrayValue?.isEmpty == true)
		#expect(fileDetail["is_local_only"]?.boolValue == true)
		#expect(fileDetail["has_image_data"]?.boolValue == false)
		#expect(fileDetail["has_file_data"]?.boolValue == true)
		let fileJSON = String(
			decoding: try MCPJSONCoding.encode(MCPJSONValue.object(fileDetail)),
			as: UTF8.self
		)
		#expect(!fileJSON.contains(secretFile))
		#expect(!fileJSON.contains("localMetadata"))
		#expect(!fileJSON.contains("bookmark"))

		await #expect(
			throws: MCPToolServiceError.toolError("Register not found")
		) {
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string(UUID().uuidString)]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams("id is required")
		) {
			try await service.callTool(name: "get_register", arguments: [:])
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams("id must be a valid UUID")
		) {
			try await service.callTool(
				name: "get_register",
				arguments: ["id": .string("not-a-uuid")]
			)
		}
		await #expect(
			throws: MCPToolServiceError.invalidParams(
				"Unexpected argument: extra"
			)
		) {
			try await service.callTool(
				name: "get_register",
				arguments: [
					"id": .string(textID.uuidString), "extra": .bool(true),
				]
			)
		}
	}
}
