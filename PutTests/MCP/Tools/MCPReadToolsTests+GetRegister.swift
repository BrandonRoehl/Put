import Foundation
import Testing

@testable import Put

extension MCPReadToolsTests {
	@Test func getRegisterExposesUrlsFileNamesAndFlagsWithoutBinaryData()
		async throws
	{
		let store = try MCPTestSupport.makeStore()
		let linkID = UUID(uuidString: "30000000-0000-0000-0000-000000000010")!
		let fileID = UUID(uuidString: "30000000-0000-0000-0000-000000000020")!
		let imageID = UUID(uuidString: "30000000-0000-0000-0000-000000000030")!
		let mixedID = UUID(uuidString: "30000000-0000-0000-0000-000000000040")!
		let urlString = "https://example.com/path?x=1"
		let secretFileBytes = "SECRET_FILE_BYTES_123"
		let secretImageBytes = "SECRET_IMAGE_BYTES_456"

		_ = try MCPTestSupport.saveRegister(
			id: linkID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .link,
			text: urlString,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data(urlString.utf8)
						)
					])
				])
			),
			captureTime: base.addingTimeInterval(1),
			entryTime: base.addingTimeInterval(1),
			in: store
		)
		let fileMetadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Report.pdf",
					originalPath: "/private/secret/Report.pdf",
					kind: .securityScopedBookmark(Data("SECRET_BOOKMARK".utf8))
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
							data: Data("file:///private/secret/Report.pdf".utf8)
						)
					])
				])
			),
			localPayload: Data(secretFileBytes.utf8),
			localMetadataPayload: try JSONEncoder().encode(fileMetadata),
			captureTime: base.addingTimeInterval(2),
			entryTime: base.addingTimeInterval(2),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: imageID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .image,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.png,
							data: Data(secretImageBytes.utf8)
						)
					])
				])
			),
			localPayload: Data(secretImageBytes.utf8),
			captureTime: base.addingTimeInterval(3),
			entryTime: base.addingTimeInterval(3),
			in: store
		)
		_ = try MCPTestSupport.saveRegister(
			id: mixedID,
			boardID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "caption",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.utf8PlainText,
							data: Data("caption".utf8)
						)
					]),
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.png,
							data: Data(secretImageBytes.utf8)
						)
					]),
				])
			),
			localPayload: Data(secretImageBytes.utf8),
			captureTime: base.addingTimeInterval(4),
			entryTime: base.addingTimeInterval(4),
			in: store
		)

		let mcp = service(store: store)
		let link = try await getRegister(linkID, service: mcp)
		#expect(
			link["urls"]?.arrayValue?.compactMap(\.stringValue) == [urlString]
		)
		#expect(link["file_names"]?.arrayValue?.isEmpty == true)
		#expect(link["text"]?.stringValue == urlString)
		#expect(link["is_local_only"]?.boolValue == false)
		#expect(link["has_image_data"]?.boolValue == false)
		#expect(link["has_file_data"]?.boolValue == false)

		let file = try await getRegister(fileID, service: mcp)
		#expect(file["text"]?.stringValue == "Report.pdf")
		#expect(file["urls"]?.arrayValue?.isEmpty == true)
		#expect(
			file["file_names"]?.arrayValue?.compactMap(\.stringValue) == [
				"Report.pdf"
			]
		)
		#expect(file["is_local_only"]?.boolValue == true)
		#expect(file["has_image_data"]?.boolValue == false)
		#expect(file["has_file_data"]?.boolValue == true)
		let fileJSON = String(
			decoding: try MCPJSONCoding.encode(MCPJSONValue.object(file)),
			as: UTF8.self
		)
		#expect(!fileJSON.contains(secretFileBytes))
		#expect(!fileJSON.contains("SECRET_BOOKMARK"))
		#expect(!fileJSON.contains("localPayload"))
		#expect(!fileJSON.contains("localMetadataPayload"))
		#expect(!fileJSON.contains("snapshotPayload"))

		let image = try await getRegister(imageID, service: mcp)
		#expect(image["text"]?.stringValue == "")
		#expect(image["urls"]?.arrayValue?.isEmpty == true)
		#expect(image["file_names"]?.arrayValue?.isEmpty == true)
		#expect(image["is_local_only"]?.boolValue == true)
		#expect(image["has_image_data"]?.boolValue == true)
		#expect(image["has_file_data"]?.boolValue == false)
		let imageJSON = String(
			decoding: try MCPJSONCoding.encode(MCPJSONValue.object(image)),
			as: UTF8.self
		)
		#expect(!imageJSON.contains(secretImageBytes))
		#expect(!imageJSON.contains("attachments"))

		let mixed = try await getRegister(mixedID, service: mcp)
		#expect(mixed["text"]?.stringValue == "caption")
		#expect(mixed["is_local_only"]?.boolValue == true)
		#expect(mixed["has_image_data"]?.boolValue == true)
		#expect(mixed["has_file_data"]?.boolValue == false)
		let mixedJSON = String(
			decoding: try MCPJSONCoding.encode(MCPJSONValue.object(mixed)),
			as: UTF8.self
		)
		#expect(!mixedJSON.contains(secretImageBytes))
	}
}
