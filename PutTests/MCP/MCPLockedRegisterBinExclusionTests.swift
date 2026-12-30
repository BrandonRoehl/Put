import Foundation
import Testing

@testable import Put

struct MCPLockedRegisterBinExclusionTests {
    private let base = MCPTestSupport.base
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private final class RefreshCounter {
        private(set) var value = 0

        func increment() {
            value += 1
        }
    }

    private struct Fixture {
        let store: SwiftDataPutStore
        let visibleBoard: RegisterBinSnapshot
        let lockedBoard: RegisterBinSnapshot
        let historyRegister: RegisterSnapshot
        let visibleRegister: RegisterSnapshot
        let lockedRegister: RegisterSnapshot
    }

    private func makeFixture() throws -> Fixture {
        let store = try MCPTestSupport.makeStore()
        let visibleBoard = try MCPTestSupport.saveBoard(
            name: "Visible",
            color: .blue,
            order: 1,
            in: store
        )
        let lockedBoard = try MCPTestSupport.saveBoard(
            name: "Locked",
            color: .red,
            order: 2,
            in: store
        )
        let historyRegister = try MCPTestSupport.saveRegister(
            boardID: historyID,
            text: "Public history item",
            entryTime: base.addingTimeInterval(1),
            in: store
        )
        let visibleRegister = try MCPTestSupport.saveRegister(
            boardID: visibleBoard.id,
            text: "Public visible item",
            entryTime: base.addingTimeInterval(2),
            in: store
        )
        let lockedRegister = try MCPTestSupport.saveRegister(
            boardID: lockedBoard.id,
            text: "Confidential locked item",
            sourceBundleID: "com.example.Secret",
            sourceAppName: "SecretApp",
            entryTime: base.addingTimeInterval(3),
            in: store
        )
        return Fixture(
            store: store,
            visibleBoard: visibleBoard,
            lockedBoard: lockedBoard,
            historyRegister: historyRegister,
            visibleRegister: visibleRegister,
            lockedRegister: lockedRegister
        )
    }

    private func assertJSONDoesNotContain(_ value: MCPJSONValue, _ secret: String) throws {
        let json = String(decoding: try MCPJSONCoding.encode(value), as: UTF8.self)
        #expect(!json.contains(secret))
    }

    private func assertLockedExclusion(
        service: PutMCPToolService,
        fixture: Fixture
    ) async throws {
        let lockedID = fixture.lockedBoard.id.uuidString
        let lockedRegisterID = fixture.lockedRegister.id.uuidString

        let listResult = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boards = try #require(listResult.objectValue?["registerBins"]?.arrayValue)
        let boardIDs = boards.compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(boardIDs.contains(historyID.uuidString))
        #expect(boardIDs.contains(fixture.visibleBoard.id.uuidString))
        #expect(!boardIDs.contains(lockedID))
        #expect(!boards.contains { $0.objectValue?["name"]?.stringValue == "Locked" })
        try assertJSONDoesNotContain(listResult, "Locked")

        let searchResult = try await service.callTool(
            name: "search_registers",
            arguments: ["query": .string("confidential")]
        )
        #expect(searchResult.objectValue?["registers"]?.arrayValue?.isEmpty == true)
        try assertJSONDoesNotContain(searchResult, "Confidential locked item")
        let allSearch = try await service.callTool(
            name: "search_registers",
            arguments: ["limit": .integer(100)]
        )
        let searchIDs = try #require(allSearch.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(searchIDs.contains(fixture.historyRegister.id.uuidString))
        #expect(searchIDs.contains(fixture.visibleRegister.id.uuidString))
        #expect(!searchIDs.contains(lockedRegisterID))
        await #expect(
            throws: MCPToolServiceError.toolError("Bin not found")
        ) {
            try await service.callTool(
                name: "search_registers",
                arguments: ["register_bin_id": .string(lockedID)]
            )
        }

        let recentResult = try await service.callTool(
            name: "list_recent_registers",
            arguments: ["limit": .integer(100)]
        )
        let recentIDs = try #require(recentResult.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(recentIDs.contains(fixture.historyRegister.id.uuidString))
        #expect(recentIDs.contains(fixture.visibleRegister.id.uuidString))
        #expect(!recentIDs.contains(lockedRegisterID))
        try assertJSONDoesNotContain(recentResult, "Confidential locked item")
        await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
            try await service.callTool(
                name: "list_recent_registers",
                arguments: ["register_bin_id": .string(lockedID)]
            )
        }

        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "get_register",
                arguments: ["id": .string(lockedRegisterID)]
            )
        }
        let visibleDetail = try await service.callTool(
            name: "get_register",
            arguments: ["id": .string(fixture.visibleRegister.id.uuidString)]
        )
        #expect(visibleDetail.objectValue?["text"]?.stringValue == "Public visible item")

        await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(fixture.visibleRegister.id.uuidString),
                    "register_bin_id": .string(lockedID),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(lockedRegisterID),
                    "register_bin_id": .string(fixture.visibleBoard.id.uuidString),
                ]
            )
        }
        #expect(try fixture.store.register(id: fixture.visibleRegister.id)?.registerBinID == fixture.visibleBoard.id)
        #expect(try fixture.store.register(id: fixture.lockedRegister.id)?.registerBinID == fixture.lockedBoard.id)
    }

    private func assertUnlockedAccess(
        service: PutMCPToolService,
        fixture: Fixture,
        refreshCounter: RefreshCounter
    ) async throws {
        let lockedID = fixture.lockedBoard.id.uuidString
        let lockedRegisterID = fixture.lockedRegister.id.uuidString

        let listResult = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boardIDs = try #require(listResult.objectValue?["registerBins"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(boardIDs.contains(lockedID))

        let search = try await service.callTool(
            name: "search_registers",
            arguments: ["query": .string("confidential")]
        )
        let searchIDs = try #require(search.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(searchIDs == [lockedRegisterID])
        let boardSearch = try await service.callTool(
            name: "search_registers",
            arguments: ["register_bin_id": .string(lockedID)]
        )
        let boardSearchIDs = try #require(boardSearch.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(boardSearchIDs == [lockedRegisterID])

        let recent = try await service.callTool(
            name: "list_recent_registers",
            arguments: ["register_bin_id": .string(lockedID)]
        )
        let recentIDs = try #require(recent.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(recentIDs == [lockedRegisterID])

        let detail = try await service.callTool(
            name: "get_register",
            arguments: ["id": .string(lockedRegisterID)]
        )
        #expect(detail.objectValue?["text"]?.stringValue == "Confidential locked item")
        #expect(
            detail.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue == lockedID
        )
        let sourceApp = try #require(detail.objectValue?["source_app"]?.objectValue)
        #expect(sourceApp["bundle_id"]?.stringValue == "com.example.Secret")
        #expect(sourceApp["name"]?.stringValue == "SecretApp")

        let movedToVisible = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(lockedRegisterID),
                "register_bin_id": .string(fixture.visibleBoard.id.uuidString),
            ]
        )
        #expect(
            movedToVisible.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue
                == fixture.visibleBoard.id.uuidString
        )
        #expect(refreshCounter.value == 1)
        #expect(try fixture.store.register(id: fixture.lockedRegister.id)?.registerBinID == fixture.visibleBoard.id)

        let movedBack = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(lockedRegisterID),
                "register_bin_id": .string(lockedID),
            ]
        )
        #expect(
            movedBack.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue == lockedID
        )
        #expect(refreshCounter.value == 2)
        #expect(try fixture.store.register(id: fixture.lockedRegister.id)?.registerBinID == fixture.lockedBoard.id)
    }

    @Test func lockAwareProviderExcludesLockedBoardsAndIgnoresStaleOrHistoryEntries() throws {
        let fixture = try makeFixture()
        let provider = LockedRegisterBinAccessProvider()
        try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])

        let accessible = try provider.accessibleRegisterBins(in: fixture.store)
        #expect(
            accessible.map(\.id) == [
                historyID, fixture.visibleBoard.id,
            ])
        #expect(try provider.isRegisterBinAccessible(fixture.lockedBoard.id, in: fixture.store) == false)
        #expect(try provider.isRegisterBinAccessible(fixture.visibleBoard.id, in: fixture.store))
        #expect(try provider.isRegisterBinAccessible(historyID, in: fixture.store))
        #expect(try provider.isRegisterBinAccessible(UUID(), in: fixture.store) == false)

        // Stale IDs and Clipboard History cannot hide a board.
        try fixture.store.setLockedRegisterBinIDs([UUID(), historyID])
        let allBoards = try provider.accessibleRegisterBins(in: fixture.store)
        #expect(
            allBoards.map(\.id) == [
                historyID, fixture.visibleBoard.id, fixture.lockedBoard.id,
            ])
        #expect(try provider.isRegisterBinAccessible(historyID, in: fixture.store))

        try fixture.store.setLockedRegisterBinIDs([])
        #expect(try provider.isRegisterBinAccessible(fixture.lockedBoard.id, in: fixture.store))
    }

    @Test func fakeLockStateExcludesLockedRegisterBinFromEveryMCPToolAndRestoresWhenUnlocked() async
        throws
    {
        let fixture = try makeFixture()
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [fixture.lockedBoard.id]
        let refreshCounter = RefreshCounter()
        let service = PutMCPToolService(
            store: fixture.store,
            access: access,
            now: { [base] in base.addingTimeInterval(100) },
            onStoreMutated: { refreshCounter.increment() }
        )

        try await assertLockedExclusion(service: service, fixture: fixture)

        // create_register_bin is unaffected and the new RegisterBin is unlocked.
        let created = try await service.callTool(
            name: "create_register_bin",
            arguments: [
                "name": .string("Created While Locked"),
                "color": .string("pink"),
            ]
        )
        let createdID = try #require(
            created.objectValue?["id"]?.stringValue.flatMap(UUID.init(uuidString:))
        )
        #expect(created.objectValue?["name"]?.stringValue == "Created While Locked")
        #expect(created.objectValue?["color"]?.stringValue == "pink")
        #expect(refreshCounter.value == 1)
        #expect(try fixture.store.lockedRegisterBinIDs().contains(createdID) == false)
        let listAfterCreate = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boardIDs = try #require(listAfterCreate.objectValue?["registerBins"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(boardIDs.contains(createdID.uuidString))
        #expect(boardIDs.contains(fixture.lockedBoard.id.uuidString) == false)

        let unlockedCounter = RefreshCounter()
        let unlockedService = PutMCPToolService(
            store: fixture.store,
            access: access,
            now: { [base] in base.addingTimeInterval(100) },
            onStoreMutated: { unlockedCounter.increment() }
        )
        access.lockedBoardIDs = []
        try await assertUnlockedAccess(
            service: unlockedService,
            fixture: fixture,
            refreshCounter: unlockedCounter
        )
    }

    @Test func realLockStateExcludesLockedRegisterBinFromEveryMCPToolAndRestoresWhenUnlocked() async
        throws
    {
        let fixture = try makeFixture()
        try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])
        let refreshCounter = RefreshCounter()
        let service = PutMCPToolService(
            store: fixture.store,
            access: LockedRegisterBinAccessProvider(),
            now: { [base] in base.addingTimeInterval(100) },
            onStoreMutated: { refreshCounter.increment() }
        )

        try await assertLockedExclusion(service: service, fixture: fixture)

        let created = try await service.callTool(
            name: "create_register_bin",
            arguments: ["name": .string("Also Created")]
        )
        #expect(created.objectValue?["color"]?.stringValue == "gray")
        #expect(refreshCounter.value == 1)
        #expect(try fixture.store.lockedRegisterBinIDs() == [fixture.lockedBoard.id])

        let unlockedCounter = RefreshCounter()
        let unlockedService = PutMCPToolService(
            store: fixture.store,
            access: LockedRegisterBinAccessProvider(),
            now: { [base] in base.addingTimeInterval(100) },
            onStoreMutated: { unlockedCounter.increment() }
        )
        try fixture.store.setLockedRegisterBinIDs([])
        try await assertUnlockedAccess(
            service: unlockedService,
            fixture: fixture,
            refreshCounter: unlockedCounter
        )
    }

    @Test func serviceConsumesInjectedAccessSeamInsteadOfReadingLockStorage() async throws {
        let fixture = try makeFixture()
        let otherBoard = try MCPTestSupport.saveBoard(
            name: "Other",
            color: .green,
            order: 3,
            in: fixture.store
        )
        let otherRegister = try MCPTestSupport.saveRegister(
            boardID: otherBoard.id,
            text: "Other board item",
            entryTime: base.addingTimeInterval(4),
            in: fixture.store
        )
        // Store lock hides visibleBoard; injected fake hides lockedBoard instead.
        try fixture.store.setLockedRegisterBinIDs([fixture.visibleBoard.id])
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [fixture.lockedBoard.id]
        let service = PutMCPToolService(store: fixture.store, access: access)

        // The service follows the injected seam, not the store's lock setting.
        let list = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boardIDs = try #require(list.objectValue?["registerBins"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(!boardIDs.contains(fixture.lockedBoard.id.uuidString))
        #expect(boardIDs.contains(fixture.visibleBoard.id.uuidString))
        #expect(boardIDs.contains(otherBoard.id.uuidString))

        let visibleDetail = try await service.callTool(
            name: "get_register",
            arguments: ["id": .string(fixture.visibleRegister.id.uuidString)]
        )
        #expect(visibleDetail.objectValue?["id"]?.stringValue == fixture.visibleRegister.id.uuidString)
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "get_register",
                arguments: ["id": .string(fixture.lockedRegister.id.uuidString)]
            )
        }

        let search = try await service.callTool(
            name: "search_registers",
            arguments: ["query": .string("Other board")]
        )
        let searchIDs = try #require(search.objectValue?["registers"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(searchIDs == [otherRegister.id.uuidString])

        // Destination accessible to the seam permits the move even though the
        // store's real lock set contains a different board.
        let moved = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(fixture.visibleRegister.id.uuidString),
                "register_bin_id": .string(otherBoard.id.uuidString),
            ]
        )
        #expect(
            moved.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue
                == otherBoard.id.uuidString
        )

        // Clearing the injected lock exposes that board even with the store lock
        // still set; the service never reads lock storage directly.
        access.lockedBoardIDs = []
        let unlockedDetail = try await service.callTool(
            name: "get_register",
            arguments: ["id": .string(fixture.lockedRegister.id.uuidString)]
        )
        #expect(unlockedDetail.objectValue?["id"]?.stringValue == fixture.lockedRegister.id.uuidString)
        #expect(try fixture.store.lockedRegisterBinIDs() == [fixture.visibleBoard.id])
    }

    @Test func productionWiringAndDefaultSettingsModelUseRealLockAwareAccess() async throws {
        let fixture = try makeFixture()
        try fixture.store.setLockedRegisterBinIDs([fixture.lockedBoard.id])

        let services = PutAppServices(store: fixture.store)
        let servicesBoardIDs = try services.access.accessibleRegisterBins(in: fixture.store).map(\.id)
        #expect(!servicesBoardIDs.contains(fixture.lockedBoard.id))
        #expect(
            try services.intentService.accessibleRegisterBins().map(\.id)
                == servicesBoardIDs)
        let service = PutMCPToolService(store: services.store, access: services.access)
        let list = try await service.callTool(name: "list_register_bins", arguments: [:])
        let boardIDs = try #require(list.objectValue?["registerBins"]?.arrayValue)
            .compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(!boardIDs.contains(fixture.lockedBoard.id.uuidString))

        let listener = FakeMCPListener()
        let model = MCPSettingsModel(
            store: fixture.store,
            listener: listener,
            tokenGenerator: { "locked-test-token" }
        )
        await model.setEnabled(true)
        let listBody = try MCPTestSupport.data(
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "tools/call",
                params: .object([
                    "name": .string("list_register_bins"),
                    "arguments": .object([:]),
                ])
            )
        )
        let response = try #require(await listener.respond(token: "locked-test-token", body: listBody))
        let root = try MCPTestSupport.responseObject(response)
        let result = try #require(root["result"]?.objectValue)
        #expect(result["isError"]?.boolValue == false)
        let payload = try #require(result["structuredContent"]?.objectValue)
        let boards = try #require(payload["registerBins"]?.arrayValue)
        let IDs = boards.compactMap { $0.objectValue?["id"]?.stringValue }
        #expect(!IDs.contains(fixture.lockedBoard.id.uuidString))
        #expect(IDs.contains(fixture.visibleBoard.id.uuidString))

        let getBody = try MCPTestSupport.data(
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "tools/call",
                params: .object([
                    "name": .string("get_register"),
                    "arguments": .object([
                        "id": .string(fixture.lockedRegister.id.uuidString)
                    ]),
                ])
            )
        )
        let errorResponse = try #require(
            await listener.respond(token: "locked-test-token", body: getBody)
        )
        let errorRoot = try MCPTestSupport.responseObject(errorResponse)
        let errorResult = try #require(errorRoot["result"]?.objectValue)
        #expect(errorResult["isError"]?.boolValue == true)
        let content = try #require(errorResult["content"]?.arrayValue)
        #expect(content.first?.objectValue?["text"]?.stringValue == "Register not found")
        #expect(errorResult["structuredContent"] == nil)
    }
}
