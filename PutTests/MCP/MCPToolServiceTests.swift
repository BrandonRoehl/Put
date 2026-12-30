import Foundation
import Testing

@testable import Put

struct MCPToolServiceTests {
    private let base = MCPTestSupport.base

    @Test func listRegisterBinsReturnsAccessibleBoardsInOrderWithCounts() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", color: .blue, order: 1, in: store)
        let locked = try MCPTestSupport.saveBoard(name: "Locked", color: .red, order: 2, in: store)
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
        _ = try MCPTestSupport.saveRegister(boardID: work.id, text: "Work one", in: store)
        _ = try MCPTestSupport.saveRegister(boardID: locked.id, text: "Locked one", in: store)
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [locked.id]
        let service = PutMCPToolService(store: store, access: access)

        let result = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boards = try #require(result.objectValue?["registerBins"]?.arrayValue)
        #expect(boards.count == 2)
        let first = try #require(boards.first?.objectValue)
        #expect(first["id"]?.stringValue == RegisterBinIdentifiers.clipboardHistory.uuidString)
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
        #expect(!boards.contains { $0.objectValue?["id"]?.stringValue == locked.id.uuidString })
    }

    @Test func searchRegistersUsesPutSearchRulesAndSummaryContract() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", color: .green, order: 1, in: store)
        let locked = try MCPTestSupport.saveBoard(name: "Locked", color: .red, order: 2, in: store)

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

        func search(_ arguments: [String: MCPJSONValue]) async throws -> [MCPJSONValue] {
            let result = try await service.callTool(
                name: "search_registers",
                arguments: arguments
            )
            return try #require(result.objectValue?["registers"]?.arrayValue)
        }

        #expect(
            try await search(["query": .string("CAFE")]).compactMap {
                $0.objectValue?["id"]?.stringValue
            } == [textID.uuidString])
        #expect(
            try await search(["query": .string("resume")]).compactMap {
                $0.objectValue?["id"]?.stringValue
            } == [richID.uuidString])
        #expect(
            try await search(["query": .string("unique-path")]).compactMap {
                $0.objectValue?["id"]?.stringValue
            } == [linkID.uuidString])
        #expect(
            try await search(["query": .string("report")]).compactMap {
                $0.objectValue?["id"]?.stringValue
            } == [fileID.uuidString])
        #expect(
            try await search(["query": .string("safari")]).compactMap {
                $0.objectValue?["id"]?.stringValue
            } == [linkID.uuidString])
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
            decoding: try MCPJSONCoding.encode(try MCPJSONValue.array(all)), as: UTF8.self)
        #expect(!json.contains(secretFileBytes))
        #expect(!json.contains(imageBytes))
        #expect(!json.contains("localPayload"))
        #expect(!json.contains("snapshotPayload"))
        #expect(!json.contains("Café locked secret"))

        let imageSummary = try #require(
            all.first { $0.objectValue?["id"]?.stringValue == imageID.uuidString }?
                .objectValue
        )
        #expect(imageSummary["text_preview"]?.stringValue == "")
        #expect(imageSummary["character_count"]?.intValue == 0)
    }

    @Test func searchOrdersAcrossRegisterBinsByEntryTimeThenUUID() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(name: "Work", order: 1, in: store)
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
        let service = PutMCPToolService(store: store, access: UnrestrictedRegisterBinAccess())

        let result = try await service.callTool(name: "search_registers", arguments: [:])
        let IDs = try #require(result.objectValue?["registers"]?.arrayValue).compactMap {
            $0.objectValue?["id"]?.stringValue
        }
        #expect(IDs == [middle.id.uuidString, lowID.uuidString, highID.uuidString])
    }

    @Test func searchValidatesArgumentsLimitsAndAccessibleFilter() async throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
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

        let defaultResult = try await service.callTool(name: "search_registers", arguments: [:])
        #expect(defaultResult.objectValue?["registers"]?.arrayValue?.count == 20)
        let limited = try await service.callTool(
            name: "search_registers",
            arguments: ["limit": .integer(5)]
        )
        let limitedIDs = try #require(limited.objectValue?["registers"]?.arrayValue).compactMap {
            $0.objectValue?["id"]?.stringValue
        }
        #expect(limitedIDs.count == 5)
        #expect(!limitedIDs.contains(lockedRegister.id.uuidString))

        let kindFiltered = try await service.callTool(
            name: "search_registers",
            arguments: ["kind": .string("link")]
        )
        #expect(kindFiltered.objectValue?["registers"]?.arrayValue?.isEmpty == true)
        let boardFiltered = try await service.callTool(
            name: "search_registers",
            arguments: ["register_bin_id": .string(RegisterBinIdentifiers.clipboardHistory.uuidString)]
        )
        #expect(boardFiltered.objectValue?["registers"]?.arrayValue?.count == 20)

        func expectInvalidParams(_ arguments: [String: MCPJSONValue]) async {
            await #expect(throws: MCPToolServiceError.self) {
                try await service.callTool(name: "search_registers", arguments: arguments)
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
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: unexpected")) {
            try await service.callTool(
                name: "list_register_bins",
                arguments: ["unexpected": .bool(true)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unknown tool: nope")) {
            try await service.callTool(name: "nope", arguments: [:])
        }
    }

    @Test func previewTruncatesAt500CharactersAndCountsFullPlainText() async throws {
        let store = try MCPTestSupport.makeStore()
        let longText = String(repeating: "a", count: 600)
        _ = try MCPTestSupport.saveRegister(
            boardID: RegisterBinIdentifiers.clipboardHistory,
            text: longText,
            in: store
        )
        let service = PutMCPToolService(store: store, access: UnrestrictedRegisterBinAccess())
        let result = try await service.callTool(name: "search_registers", arguments: [:])
        let summary = try #require(
            result.objectValue?["registers"]?.arrayValue?.first?.objectValue
        )
        let preview = try #require(summary["text_preview"]?.stringValue)
        #expect(preview.count == 500)
        #expect(summary["text_truncated"]?.boolValue == true)
        #expect(summary["character_count"]?.intValue == 600)
    }

    @Test func storageFailureReturnsConciseToolError() async throws {
        let store = try MCPTestSupport.makeStore()
        let failing = FailingMCPQueryStore(base: store)
        let service = PutMCPToolService(store: failing, access: UnrestrictedRegisterBinAccess())
        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(name: "list_register_bins", arguments: [:])
        }
        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(name: "search_registers", arguments: [:])
        }
    }
}

extension MCPJSONValue {
    var boolValue: Bool? {
        guard case .bool(let value) = self else { return nil }
        return value
    }
}

@MainActor
private final class FailingMCPQueryStore: PutStore {
    let base: any PutStore

    init(base: any PutStore) {
        self.base = base
    }

    func saveRegisterBin(_ board: RegisterBinSnapshot) throws { try base.saveRegisterBin(board) }
    func deleteRegisterBin(id: UUID) throws { try base.deleteRegisterBin(id: id) }
    func registerBin(id: UUID) throws -> RegisterBinSnapshot? { try base.registerBin(id: id) }
    func registerBins() throws -> [RegisterBinSnapshot] {
        throw PutStoreError.registerBinNotFound(UUID())
    }
    func createRegisterBin(name: String, color: RegisterBinPalette, at date: Date) throws
        -> RegisterBinSnapshot
    { try base.createRegisterBin(name: name, color: color, at: date) }
    func renameRegisterBin(id: UUID, to name: String, at date: Date) throws
        -> RegisterBinSnapshot?
    { try base.renameRegisterBin(id: id, to: name, at: date) }
    func recolorRegisterBin(id: UUID, color: RegisterBinPalette, at date: Date) throws
        -> RegisterBinSnapshot?
    { try base.recolorRegisterBin(id: id, color: color, at: date) }
    func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws {
        try base.reorderRegisterBins(orderedCustomIDs, at: date)
    }
    func deleteCustomRegisterBin(id: UUID, at date: Date) throws {
        try base.deleteCustomRegisterBin(id: id, at: date)
    }
    func saveRegister(_ register: RegisterSnapshot) throws { try base.saveRegister(register) }
    func deleteRegister(id: UUID) throws { try base.deleteRegister(id: id) }
    @discardableResult
    func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID> { try base.deleteRegisters(ids: ids, accessible: accessible) }
    func register(id: UUID) throws -> RegisterSnapshot? { try base.register(id: id) }
    func registers() throws -> [RegisterSnapshot] { try base.registers() }
    func moveRegister(id: UUID, toRegisterBin destinationID: UUID, at date: Date) throws
        -> RegisterSnapshot?
    { try base.moveRegister(id: id, toRegisterBin: destinationID, at: date) }
    func moveRegisters(ids: [UUID], toRegisterBin destinationID: UUID, at date: Date, accessible: Set<UUID>) throws
        -> [UUID]
    { try base.moveRegisters(ids: ids, toRegisterBin: destinationID, at: date, accessible: accessible) }
    func refreshEntryTime(id: UUID, at date: Date) throws -> RegisterSnapshot? {
        try base.refreshEntryTime(id: id, at: date)
    }
    func setSetting(_ value: String, forKey key: String) throws {
        try base.setSetting(value, forKey: key)
    }
    func setting(forKey key: String) throws -> String? { try base.setting(forKey: key) }
    func setHistoryCapacity(_ count: Int) throws { try base.setHistoryCapacity(count) }
    func historyCapacity() throws -> Int { try base.historyCapacity() }
    func projectionSnapshot() throws -> ProjectionSnapshot { try base.projectionSnapshot() }
    func canonicalProjectionSource() throws -> CanonicalProjectionSource {
        try base.canonicalProjectionSource()
    }
    func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
        try base.applyRemoteRegisterBin(board)
    }
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        try base.applyRemoteRegister(register)
    }
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
    }
    func applyRemote(_ snapshot: ProjectionSnapshot) throws { try base.applyRemote(snapshot) }
    func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
        try base.newestClipboardHistoryRegister()
    }
    func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
        try base.clipboardHistoryRegisters()
    }
    func trimClipboardHistory() throws { try base.trimClipboardHistory() }
    func trimClipboardHistory(at date: Date) throws -> [UUID] {
        try base.trimClipboardHistory(at: date)
    }
    func clearClipboardHistory() throws -> Int { try base.clearClipboardHistory() }
    func registerCount(onRegisterBin boardID: UUID) throws -> Int {
        throw PutStoreError.registerBinNotFound(boardID)
    }
    func registerMatches(_ request: RegisterSearchRequest) async throws -> [RegisterSnapshot] {
        throw PutStoreError.registerNotFound(UUID())
    }
}
