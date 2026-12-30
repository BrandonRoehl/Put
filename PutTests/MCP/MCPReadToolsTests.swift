import Foundation
import Testing

@testable import Put

struct MCPReadToolsTests {
    private let base = MCPTestSupport.base

    private func service(
        store: any PutStore,
        access: any RegisterBinAccessProviding = UnrestrictedRegisterBinAccess()
    ) -> PutMCPToolService {
        PutMCPToolService(store: store, access: access)
    }

    private func getRegister(
        _ id: UUID,
        service: PutMCPToolService
    ) async throws -> [String: MCPJSONValue] {
        let result = try await service.callTool(
            name: MCPToolNames.getRegister,
            arguments: ["id": .string(id.uuidString)]
        )
        return try #require(result.objectValue)
    }

    private func parseISO(_ value: MCPJSONValue?) -> Date? {
        guard let string = value?.stringValue else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string)
    }

    @Test func getRegisterReturnsFullFieldsForAccessibleRegister() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", color: .green, order: 1, in: store)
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
                "id", "kind", "text", "urls", "file_names", "source_app", "registerBin",
                "capture_time", "entry_time", "is_local_only", "has_image_data",
                "has_file_data",
            ])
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

    @Test func getRegisterExposesUrlsFileNamesAndFlagsWithoutBinaryData() async throws {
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
        #expect(link["urls"]?.arrayValue?.compactMap(\.stringValue) == [urlString])
        #expect(link["file_names"]?.arrayValue?.isEmpty == true)
        #expect(link["text"]?.stringValue == urlString)
        #expect(link["is_local_only"]?.boolValue == false)
        #expect(link["has_image_data"]?.boolValue == false)
        #expect(link["has_file_data"]?.boolValue == false)

        let file = try await getRegister(fileID, service: mcp)
        #expect(file["text"]?.stringValue == "Report.pdf")
        #expect(file["urls"]?.arrayValue?.isEmpty == true)
        #expect(file["file_names"]?.arrayValue?.compactMap(\.stringValue) == ["Report.pdf"])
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

    @Test func getRegisterMissingAndLockedReturnIdenticalNotFoundError() async throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
        let lockedID = UUID(uuidString: "30000000-0000-0000-0000-000000000050")!
        _ = try MCPTestSupport.saveRegister(
            id: lockedID,
            boardID: locked.id,
            text: "Locked Secret",
            in: store
        )
        let missingID = UUID(uuidString: "30000000-0000-0000-0000-00000000FFFF")!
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

    @Test func listRecentRegistersOrdersFiltersLimitsAndExcludesLocked() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", order: 1, in: store)
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 2, in: store)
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

        func recent(_ arguments: [String: MCPJSONValue]) async throws -> [MCPJSONValue] {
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
        #expect(ids(all) == [linkID.uuidString, lowID.uuidString, highID.uuidString])
        let firstSummary = try #require(all.first?.objectValue)
        #expect(firstSummary["kind"]?.stringValue == "link")
        #expect(firstSummary["text_preview"]?.stringValue == "https://example.com/recent")
        #expect(firstSummary["source_app"]?.objectValue != nil)
        #expect(firstSummary["registerBin"]?.objectValue?["id"]?.stringValue == work.id.uuidString)
        #expect(firstSummary["capture_time"] != nil)
        #expect(firstSummary["entry_time"] != nil)
        let json = String(
            decoding: try MCPJSONCoding.encode(MCPJSONValue.array(all)),
            as: UTF8.self
        )
        #expect(!json.contains(secret))
        #expect(!json.contains("Locked newest"))

        #expect(ids(try await recent(["register_bin_id": .string(work.id.uuidString)])) == [
            linkID.uuidString, lowID.uuidString,
        ])
        #expect(ids(try await recent(["kind": .string("text")])) == [
            lowID.uuidString, highID.uuidString,
        ])
        #expect(ids(try await recent(["kind": .string("link")])) == [linkID.uuidString])
        #expect(ids(try await recent(["limit": .integer(1)])) == [linkID.uuidString])
        #expect(ids(try await recent(["limit": .integer(2)])) == [
            linkID.uuidString, lowID.uuidString,
        ])
        #expect(
            ids(
                try await recent([
                    "register_bin_id": .string(work.id.uuidString),
                    "kind": .string("text"),
                    "limit": .integer(1),
                ])
            ) == [lowID.uuidString])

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

    @Test func listRecentDefaultsTo20AndInvalidArgumentsDoNotMutateState() async throws {
        let store = try MCPTestSupport.makeStore()
        for index in 0..<25 {
            _ = try MCPTestSupport.saveRegister(
                boardID: RegisterBinIdentifiers.clipboardHistory,
                text: "Recent \(index)",
                captureTime: base.addingTimeInterval(Double(index)),
                entryTime: base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        let before = try store.registers()
        let mcp = service(store: store)

        let defaultResult = try await mcp.callTool(
            name: MCPToolNames.listRecentRegisters,
            arguments: [:]
        )
        #expect(
            defaultResult.objectValue?["registers"]?.arrayValue?.count == 20
        )
        let maxResult = try await mcp.callTool(
            name: MCPToolNames.listRecentRegisters,
            arguments: ["limit": .integer(100)]
        )
        #expect(
            maxResult.objectValue?["registers"]?.arrayValue?.count == 25
        )

        func expectInvalidParams(
            tool: String,
            arguments: [String: MCPJSONValue]
        ) async {
            await #expect(throws: MCPToolServiceError.self) {
                try await mcp.callTool(name: tool, arguments: arguments)
            }
        }
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["limit": .integer(0)]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["limit": .integer(101)]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["limit": .string("5")]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["limit": .number(1.5)]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["kind": .string("unknown")]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["register_bin_id": .string("not-a-uuid")]
        )
        await expectInvalidParams(
            tool: MCPToolNames.listRecentRegisters,
            arguments: ["query": .string("unexpected")]
        )
        await expectInvalidParams(tool: MCPToolNames.getRegister, arguments: [:])
        await expectInvalidParams(
            tool: MCPToolNames.getRegister,
            arguments: ["id": .string("not-a-uuid")]
        )
        await expectInvalidParams(
            tool: MCPToolNames.getRegister,
            arguments: [
                "id": .string(RegisterBinIdentifiers.clipboardHistory.uuidString),
                "unexpected": .bool(true),
            ]
        )
        #expect(try store.registers() == before)
    }
}
