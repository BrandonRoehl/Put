import Foundation
import Testing

@testable import Put

struct MCPToolContractTests {
    private let base = MCPTestSupport.base
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        try MCPTestSupport.makeStore()
    }

    private func snapshotJSON(_ snapshot: PasteboardSnapshot) throws -> Data {
        try JSONEncoder().encode(snapshot)
    }

    private func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    @Test func getRegisterReturnsFullFieldsWithoutBinaryContent() async throws {
        let store = try makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", color: .blue, order: 1, in: store)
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
        let service = PutMCPToolService(store: store, access: UnrestrictedRegisterBinAccess())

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
        #expect(linkDetail["urls"]?.arrayValue?.compactMap(\.stringValue) == [link])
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
            decoding: try MCPJSONCoding.encode(MCPJSONValue.object(imageDetail)),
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
        #expect(fileDetail["file_names"]?.arrayValue?.compactMap(\.stringValue) == ["Report.pdf"])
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

        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "get_register",
                arguments: ["id": .string(UUID().uuidString)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("id is required")) {
            try await service.callTool(name: "get_register", arguments: [:])
        }
        await #expect(throws: MCPToolServiceError.invalidParams("id must be a valid UUID")) {
            try await service.callTool(
                name: "get_register",
                arguments: ["id": .string("not-a-uuid")]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: extra")) {
            try await service.callTool(
                name: "get_register",
                arguments: ["id": .string(textID.uuidString), "extra": .bool(true)]
            )
        }
    }

    @Test func listRecentRegistersOrdersFiltersAndValidates() async throws {
        let store = try makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", order: 1, in: store)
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
        let service = PutMCPToolService(store: store, access: UnrestrictedRegisterBinAccess())

        func IDs(_ arguments: [String: MCPJSONValue]) async throws -> [String] {
            let result = try await service.callTool(
                name: "list_recent_registers",
                arguments: arguments
            )
            return try #require(result.objectValue?["registers"]?.arrayValue).compactMap {
                $0.objectValue?["id"]?.stringValue
            }
        }

        let limited = try await IDs(["limit": .integer(3)])
        #expect(limited.count == 3)
        #expect(limited[0] == newest.id.uuidString)
        #expect(limited[1] != old.id.uuidString)
        #expect(limited[2] != old.id.uuidString)
        #expect(!limited.contains(old.id.uuidString))
        #expect(!limited.contains(link.id.uuidString))

        let filteredBoard = try await IDs([
            "register_bin_id": .string(historyID.uuidString),
            "limit": .integer(10),
        ])
        #expect(filteredBoard == [newest.id.uuidString, old.id.uuidString])

        let filteredKind = try await IDs(["kind": .string("link")])
        #expect(filteredKind == [link.id.uuidString])

        let all = try await IDs(["limit": .integer(100)])
        #expect(all.count == 28)
        #expect(all.first == newest.id.uuidString)

        await #expect(throws: MCPToolServiceError.invalidParams("limit must be between 1 and 100")) {
            try await service.callTool(
                name: "list_recent_registers",
                arguments: ["limit": .integer(0)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("limit must be between 1 and 100")) {
            try await service.callTool(
                name: "list_recent_registers",
                arguments: ["limit": .integer(101)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("kind must be one of: text, richText, link, image, files")) {
            try await service.callTool(
                name: "list_recent_registers",
                arguments: ["kind": .string("unknown")]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_bin_id must be a valid UUID")) {
            try await service.callTool(
                name: "list_recent_registers",
                arguments: ["register_bin_id": .string("nope")]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: query")) {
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

    @Test func createRegisterBinValidatesTrimsDefaultsColorAndRefreshes() async throws {
        let store = try makeStore()
        let timestamp = base.addingTimeInterval(99)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { timestamp },
            onStoreMutated: { refreshCount += 1 }
        )

        let defaultResult = try await service.callTool(
            name: "create_register_bin",
            arguments: ["name": .string("  New Board  ")]
        )
        let summary = try #require(defaultResult.objectValue)
        let boardID = try #require(summary["id"]?.stringValue.flatMap(UUID.init(uuidString:)))
        #expect(summary["name"]?.stringValue == "New Board")
        #expect(summary["color"]?.stringValue == "gray")
        #expect(summary["is_clipboard_history"]?.boolValue == false)
        #expect(summary["register_count"]?.intValue == 0)
        #expect(refreshCount == 1)
        let saved = try #require(try store.registerBin(id: boardID))
        #expect(saved.name == "New Board")
        #expect(saved.color == .gray)
        #expect(saved.updatedAt == timestamp)

        let colored = try await service.callTool(
            name: "create_register_bin",
            arguments: [
                "name": .string("Blue Board"),
                "color": .string("blue"),
            ]
        )
        #expect(colored.objectValue?["color"]?.stringValue == "blue")
        #expect(refreshCount == 2)

        let boardsBefore = try store.registerBins().count
        await #expect(throws: MCPToolServiceError.toolError("Name cannot be blank")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("   ")]
            )
        }
        #expect(refreshCount == 2)
        #expect(try store.registerBins().count == boardsBefore)
        await #expect(throws: MCPToolServiceError.invalidParams("name is required")) {
            try await service.callTool(name: "create_register_bin", arguments: [:])
        }
        await #expect(throws: MCPToolServiceError.invalidParams("name must be a string")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .integer(1)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("color must be one of: red, orange, yellow, green, blue, purple, pink, gray")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("Board"), "color": .string("teal")]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: extra")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("Board"), "extra": .bool(true)]
            )
        }

        store.injectedSaveFailure = PutStoreError.invalidHistoryCapacity(0)
        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("Failing Board")]
            )
        }
        #expect(refreshCount == 2)
        #expect(try store.registerBins().count == boardsBefore)
        #expect(try store.registerBins().allSatisfy { $0.name != "Failing Board" })
    }

    @Test func moveRegisterUsesCanonicalMoveIsIdempotentAndRefreshes() async throws {
        let store = try makeStore()
        let source = try MCPTestSupport.saveBoard(name: "Source", order: 1, in: store)
        let destination = try MCPTestSupport.saveBoard(name: "Destination", order: 2, in: store)
        let capture = base.addingTimeInterval(10)
        let originalEntry = base.addingTimeInterval(20)
        let register = try MCPTestSupport.saveRegister(
            boardID: source.id,
            text: "Movable",
            captureTime: capture,
            entryTime: originalEntry,
            in: store
        )
        let moveTime = base.addingTimeInterval(100)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { moveTime },
            onStoreMutated: { refreshCount += 1 }
        )

        let movedResult = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(register.id.uuidString),
                "register_bin_id": .string(destination.id.uuidString),
            ]
        )
        let movedSummary = try #require(movedResult.objectValue)
        #expect(movedSummary["id"]?.stringValue == register.id.uuidString)
        #expect(movedSummary["kind"]?.stringValue == "text")
        #expect(movedSummary["text_preview"]?.stringValue == "Movable")
        let movedBoard = try #require(movedSummary["registerBin"]?.objectValue)
        #expect(movedBoard["id"]?.stringValue == destination.id.uuidString)
        #expect(movedBoard["name"]?.stringValue == "Destination")
        #expect(movedBoard["register_count"]?.intValue == 1)
        #expect(refreshCount == 1)
        let stored = try #require(try store.register(id: register.id))
        #expect(stored.registerBinID == destination.id)
        #expect(stored.captureTime == capture)
        #expect(stored.entryTime == moveTime)
        #expect(try store.registerCount(onRegisterBin: source.id) == 0)

        let idempotent = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(register.id.uuidString),
                "register_bin_id": .string(destination.id.uuidString),
            ]
        )
        #expect(idempotent.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue == destination.id.uuidString)
        #expect(refreshCount == 2)
        let afterIdempotent = try #require(try store.register(id: register.id))
        #expect(afterIdempotent.registerBinID == destination.id)
        #expect(afterIdempotent.entryTime == moveTime)
        #expect(afterIdempotent.captureTime == capture)

        await #expect(throws: MCPToolServiceError.invalidParams("register_id is required")) {
            try await service.callTool(
                name: "move_register",
                arguments: ["register_bin_id": .string(destination.id.uuidString)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_bin_id is required")) {
            try await service.callTool(
                name: "move_register",
                arguments: ["register_id": .string(register.id.uuidString)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_id must be a valid UUID")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string("bad"),
                    "register_bin_id": .string(destination.id.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(UUID().uuidString),
                    "register_bin_id": .string(destination.id.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(register.id.uuidString),
                    "register_bin_id": .string(UUID().uuidString),
                ]
            )
        }

        store.injectedSaveFailure = PutStoreError.invalidHistoryCapacity(0)
        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(register.id.uuidString),
                    "register_bin_id": .string(source.id.uuidString),
                ]
            )
        }
        #expect(refreshCount == 2)
        #expect(try store.register(id: register.id)?.registerBinID == destination.id)
    }
}
