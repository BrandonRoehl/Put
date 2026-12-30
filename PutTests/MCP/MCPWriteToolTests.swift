import Foundation
import Testing

@testable import Put

private enum MCPWriteTestError: Error, Equatable {
    case saveFailed
}

struct MCPWriteToolTests {
    private let base = MCPTestSupport.base
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func date(from value: MCPJSONValue?) -> Date? {
        guard let string = value?.stringValue else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: string)
    }

    @Test func createRegisterBinTrimsNameDefaultsGrayAndNotifiesOnce() async throws {
        let store = try MCPTestSupport.makeStore()
        let creationDate = base.addingTimeInterval(500)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { creationDate },
            onStoreMutated: { refreshCount += 1 }
        )

        let result = try await service.callTool(
            name: "create_register_bin",
            arguments: ["name": .string("  Work \n")]
        )
        let summary = try #require(result.objectValue)
        let idString = try #require(summary["id"]?.stringValue)
        let id = try #require(UUID(uuidString: idString))
        #expect(summary["name"]?.stringValue == "Work")
        #expect(summary["color"]?.stringValue == "gray")
        #expect(summary["is_clipboard_history"]?.boolValue == false)
        #expect(summary["register_count"]?.intValue == 0)
        #expect(refreshCount == 1)

        let board = try #require(try store.registerBin(id: id))
        #expect(board.name == "Work")
        #expect(board.colorName == RegisterBinPalette.gray.rawValue)
        #expect(board.orderIndex == 1)
        #expect(board.updatedAt == creationDate)
        #expect(try store.registerBins().map(\.id) == [historyID, id])

        let colored = try await service.callTool(
            name: "create_register_bin",
            arguments: [
                "name": .string("  Work  "),
                "color": .string("purple"),
            ]
        )
        let coloredSummary = try #require(colored.objectValue)
        let coloredIDString = try #require(coloredSummary["id"]?.stringValue)
        let coloredID = try #require(UUID(uuidString: coloredIDString))
        #expect(coloredID != id)
        #expect(coloredSummary["name"]?.stringValue == "Work")
        #expect(coloredSummary["color"]?.stringValue == "purple")
        #expect(refreshCount == 2)
        let coloredBoard = try #require(try store.registerBin(id: coloredID))
        #expect(coloredBoard.colorName == RegisterBinPalette.purple.rawValue)
        #expect(coloredBoard.orderIndex == 2)
        #expect(try store.registerBins().map(\.id) == [historyID, id, coloredID])
    }

    @Test func createRegisterBinAcceptsEveryPaletteColor() async throws {
        let store = try MCPTestSupport.makeStore()
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess()
        )
        for color in RegisterBinPalette.allCases {
            let result = try await service.callTool(
                name: "create_register_bin",
                arguments: [
                    "name": .string(color.displayName),
                    "color": .string(color.rawValue),
                ]
            )
            #expect(result.objectValue?["color"]?.stringValue == color.rawValue)
        }
        #expect(try store.registerBins().filter(\.isCustom).count == RegisterBinPalette.allCases.count)
    }

    @Test func createRegisterBinRejectsBlankNameAndInvalidArgumentsWithoutMutationOrRefresh() async throws {
        let store = try MCPTestSupport.makeStore()
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            onStoreMutated: { refreshCount += 1 }
        )
        let before = try store.registerBins()

        await #expect(throws: MCPToolServiceError.toolError("Name cannot be blank")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("")]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Name cannot be blank")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("  \n\t ")]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("name is required")) {
            try await service.callTool(name: "create_register_bin", arguments: [:])
        }
        await #expect(throws: MCPToolServiceError.invalidParams("name must be a string")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .integer(1)]
            )
        }
        await #expect(
            throws: MCPToolServiceError.invalidParams(
                "color must be one of: red, orange, yellow, green, blue, purple, pink, gray"
            )
        ) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: [
                    "name": .string("Work"),
                    "color": .string("teal"),
                ]
            )
        }
        await #expect(
            throws: MCPToolServiceError.invalidParams(
                "color must be one of: red, orange, yellow, green, blue, purple, pink, gray"
            )
        ) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: [
                    "name": .string("Work"),
                    "color": .integer(3),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: extra")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: [
                    "name": .string("Work"),
                    "extra": .bool(true),
                ]
            )
        }

        #expect(try store.registerBins() == before)
        #expect(refreshCount == 0)
    }

    @Test func createRegisterBinStorageFailureReturnsToolErrorWithoutRefresh() async throws {
        let store = try MCPTestSupport.makeStore()
        let before = try store.registerBins()
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            onStoreMutated: { refreshCount += 1 }
        )
        store.injectedSaveFailure = MCPWriteTestError.saveFailed

        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(
                name: "create_register_bin",
                arguments: ["name": .string("Unsaved")]
            )
        }

        #expect(try store.registerBins() == before)
        #expect(refreshCount == 0)
    }

    @Test func moveRegisterMovesToAccessibleRegisterBinPreservesCaptureRefreshesEntryAndNotifiesOnce() async
        throws
    {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(
            name: "Work",
            color: .blue,
            order: 1,
            in: store
        )
        let existing = try MCPTestSupport.saveRegister(
            boardID: work.id,
            text: "Existing",
            entryTime: base.addingTimeInterval(5),
            in: store
        )
        let registerID = UUID(uuidString: "20000000-0000-0000-0000-0000000000A0")!
        let captured = base.addingTimeInterval(2)
        _ = try MCPTestSupport.saveRegister(
            id: registerID,
            boardID: historyID,
            kind: .text,
            text: "Move me",
            sourceBundleID: "com.apple.Notes",
            sourceAppName: "Notes",
            captureTime: captured,
            entryTime: base.addingTimeInterval(10),
            in: store
        )
        let moveDate = base.addingTimeInterval(100)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { moveDate },
            onStoreMutated: { refreshCount += 1 }
        )

        let result = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(registerID.uuidString),
                "register_bin_id": .string(work.id.uuidString),
            ]
        )
        let summary = try #require(result.objectValue)
        #expect(summary["id"]?.stringValue == registerID.uuidString)
        #expect(summary["kind"]?.stringValue == "text")
        #expect(summary["text_preview"]?.stringValue == "Move me")
        #expect(summary["text_truncated"]?.boolValue == false)
        #expect(summary["character_count"]?.intValue == "Move me".count)
        let sourceApp = try #require(summary["source_app"]?.objectValue)
        #expect(sourceApp["bundle_id"]?.stringValue == "com.apple.Notes")
        #expect(sourceApp["name"]?.stringValue == "Notes")
        let registerBin = try #require(summary["registerBin"]?.objectValue)
        #expect(registerBin["id"]?.stringValue == work.id.uuidString)
        #expect(registerBin["name"]?.stringValue == "Work")
        #expect(registerBin["color"]?.stringValue == "blue")
        #expect(registerBin["is_clipboard_history"]?.boolValue == false)
        #expect(registerBin["register_count"]?.intValue == 2)
        #expect(date(from: summary["capture_time"]) == captured)
        #expect(date(from: summary["entry_time"]) == moveDate)
        #expect(refreshCount == 1)

        let canonical = try #require(try store.register(id: registerID))
        #expect(canonical.registerBinID == work.id)
        #expect(canonical.captureTime == captured)
        #expect(canonical.entryTime == moveDate)
        #expect(canonical.updatedAt == moveDate)
        #expect(try store.registers(onRegisterBin: work.id).map(\.id) == [registerID, existing.id])
        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.registerCount(onRegisterBin: work.id) == 2)
    }

    @Test func moveRegisterToCurrentRegisterBinIsIdempotentAndNotifiesOnce() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(
            name: "Work",
            color: .green,
            order: 1,
            in: store
        )
        let captured = base.addingTimeInterval(2)
        let entered = base.addingTimeInterval(10)
        let register = try MCPTestSupport.saveRegister(
            boardID: work.id,
            text: "Already here",
            captureTime: captured,
            entryTime: entered,
            in: store
        )
        let before = try #require(try store.register(id: register.id))
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { self.base.addingTimeInterval(500) },
            onStoreMutated: { refreshCount += 1 }
        )

        let result = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(register.id.uuidString),
                "register_bin_id": .string(work.id.uuidString),
            ]
        )
        let summary = try #require(result.objectValue)
        #expect(summary["id"]?.stringValue == register.id.uuidString)
        #expect(date(from: summary["entry_time"]) == entered)
        #expect(date(from: summary["capture_time"]) == captured)
        let registerBin = try #require(summary["registerBin"]?.objectValue)
        #expect(registerBin["register_count"]?.intValue == 1)
        #expect(try store.register(id: register.id) == before)
        #expect(try store.registers(onRegisterBin: work.id).map(\.id) == [register.id])
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterRejectsInvalidMissingLockedTargetsAndSourcesWithoutRefresh() async throws {
        let store = try MCPTestSupport.makeStore()
        let access = FakeRegisterBinAccess()
        let work = try MCPTestSupport.saveBoard(
            name: "Work",
            color: .blue,
            order: 1,
            in: store
        )
        let locked = try MCPTestSupport.saveBoard(
            name: "Locked",
            color: .red,
            order: 2,
            in: store
        )
        access.lockedBoardIDs.insert(locked.id)
        let movable = try MCPTestSupport.saveRegister(
            boardID: historyID,
            text: "Movable",
            entryTime: base.addingTimeInterval(10),
            in: store
        )
        let lockedRegister = try MCPTestSupport.saveRegister(
            boardID: locked.id,
            text: "Secret",
            entryTime: base.addingTimeInterval(20),
            in: store
        )
        let beforeMovable = try #require(try store.register(id: movable.id))
        let beforeLocked = try #require(try store.register(id: lockedRegister.id))
        let moveDate = base.addingTimeInterval(100)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: access,
            now: { moveDate },
            onStoreMutated: { refreshCount += 1 }
        )

        await #expect(throws: MCPToolServiceError.invalidParams("register_id is required")) {
            try await service.callTool(
                name: "move_register",
                arguments: ["register_bin_id": .string(work.id.uuidString)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_bin_id is required")) {
            try await service.callTool(
                name: "move_register",
                arguments: ["register_id": .string(movable.id.uuidString)]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_id must be a valid UUID")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string("not-a-uuid"),
                    "register_bin_id": .string(work.id.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("register_bin_id must be a valid UUID")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(movable.id.uuidString),
                    "register_bin_id": .integer(1),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.invalidParams("Unexpected argument: extra")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(movable.id.uuidString),
                    "register_bin_id": .string(work.id.uuidString),
                    "extra": .bool(true),
                ]
            )
        }

        let missingRegisterID = UUID()
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(missingRegisterID.uuidString),
                    "register_bin_id": .string(work.id.uuidString),
                ]
            )
        }
        let missingBoardID = UUID()
        await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(movable.id.uuidString),
                    "register_bin_id": .string(missingBoardID.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Bin not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(movable.id.uuidString),
                    "register_bin_id": .string(locked.id.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(lockedRegister.id.uuidString),
                    "register_bin_id": .string(work.id.uuidString),
                ]
            )
        }
        await #expect(throws: MCPToolServiceError.toolError("Register not found")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(lockedRegister.id.uuidString),
                    "register_bin_id": .string(locked.id.uuidString),
                ]
            )
        }

        #expect(try store.register(id: movable.id) == beforeMovable)
        #expect(try store.register(id: lockedRegister.id) == beforeLocked)
        #expect(try store.registers(onRegisterBin: work.id).isEmpty)
        #expect(refreshCount == 0)

        access.lockedBoardIDs.remove(locked.id)
        let moved = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(movable.id.uuidString),
                "register_bin_id": .string(locked.id.uuidString),
            ]
        )
        #expect(moved.objectValue?["id"]?.stringValue == movable.id.uuidString)
        #expect(moved.objectValue?["registerBin"]?.objectValue?["id"]?.stringValue == locked.id.uuidString)
        #expect(try store.register(id: movable.id)?.registerBinID == locked.id)
        #expect(refreshCount == 1)
    }

    @Test func moveRegisterIntoClipboardHistoryAppliesCapacityEvictionAndReturnsUpdatedCount() async
        throws
    {
        let store = try MCPTestSupport.makeStore()
        let custom = try MCPTestSupport.saveBoard(
            name: "Custom",
            color: .orange,
            order: 1,
            in: store
        )
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let oldest = try MCPTestSupport.saveRegister(
            boardID: historyID,
            text: "Oldest",
            entryTime: base,
            in: store
        )
        let newer = try MCPTestSupport.saveRegister(
            boardID: historyID,
            text: "Newer",
            entryTime: base.addingTimeInterval(1),
            in: store
        )
        let movingID = UUID()
        let captured = base.addingTimeInterval(0.5)
        _ = try MCPTestSupport.saveRegister(
            id: movingID,
            boardID: custom.id,
            text: "Moving",
            captureTime: captured,
            entryTime: base.addingTimeInterval(50),
            in: store
        )
        let moveDate = base.addingTimeInterval(500)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { moveDate },
            onStoreMutated: { refreshCount += 1 }
        )

        let result = try await service.callTool(
            name: "move_register",
            arguments: [
                "register_id": .string(movingID.uuidString),
                "register_bin_id": .string(historyID.uuidString),
            ]
        )
        let summary = try #require(result.objectValue)
        #expect(summary["id"]?.stringValue == movingID.uuidString)
        #expect(date(from: summary["entry_time"]) == moveDate)
        #expect(date(from: summary["capture_time"]) == captured)
        let registerBin = try #require(summary["registerBin"]?.objectValue)
        #expect(registerBin["id"]?.stringValue == historyID.uuidString)
        #expect(registerBin["is_clipboard_history"]?.boolValue == true)
        #expect(registerBin["register_count"]?.intValue == 2)
        #expect(refreshCount == 1)

        let history = try store.clipboardHistoryRegisters()
        #expect(history.map(\.id) == [movingID, newer.id])
        #expect(history.first?.captureTime == captured)
        #expect(history.first?.entryTime == moveDate)
        #expect(try store.register(id: oldest.id) == nil)
        #expect(try store.registers(onRegisterBin: custom.id).isEmpty)
    }

    @Test func moveRegisterStorageFailureReturnsToolErrorRollsBackAndNotifiesNothing() async throws {
        let store = try MCPTestSupport.makeStore()
        let work = try MCPTestSupport.saveBoard(
            name: "Work",
            color: .purple,
            order: 1,
            in: store
        )
        let registerID = UUID()
        let captured = base.addingTimeInterval(1)
        _ = try MCPTestSupport.saveRegister(
            id: registerID,
            boardID: historyID,
            text: "Unmovable",
            captureTime: captured,
            entryTime: base.addingTimeInterval(10),
            in: store
        )
        let before = try #require(try store.register(id: registerID))
        let destinationBefore = try store.registers(onRegisterBin: work.id)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: UnrestrictedRegisterBinAccess(),
            now: { self.base.addingTimeInterval(100) },
            onStoreMutated: { refreshCount += 1 }
        )
        store.injectedSaveFailure = MCPWriteTestError.saveFailed

        await #expect(throws: MCPToolServiceError.toolError("Storage failure")) {
            try await service.callTool(
                name: "move_register",
                arguments: [
                    "register_id": .string(registerID.uuidString),
                    "register_bin_id": .string(work.id.uuidString),
                ]
            )
        }

        #expect(try store.register(id: registerID) == before)
        #expect(try store.registers(onRegisterBin: work.id) == destinationBefore)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [registerID])
        #expect(refreshCount == 0)
    }

    @Test func writeToolsRunSharedOverlayAndSyncRefreshHooksThroughSettingsModel() async throws {
        let store = try MCPTestSupport.makeStore()
        let access = FakeRegisterBinAccess()
        let now = base.addingTimeInterval(250)
        let services = PutAppServices(
            store: store,
            access: access,
            now: { now }
        )
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )
        let listener = FakeMCPListener()
        let model = MCPSettingsModel(
            store: store,
            listener: listener,
            access: access,
            tokenGenerator: { "write-token" },
            now: { now },
            onStoreMutated: { services.notifyStoreMutated() }
        )
        await model.setEnabled(true)

        func invoke(
            id: Int,
            name: String,
            arguments: [String: MCPJSONValue]
        ) async throws -> [String: MCPJSONValue] {
            let body = try MCPTestSupport.data(
                MCPTestSupport.requestBody(
                    id: .integer(id),
                    method: "tools/call",
                    params: .object([
                        "name": .string(name),
                        "arguments": .object(arguments),
                    ])
                )
            )
            let response = await model.handleHTTPRequest(
                MCPHTTPRequest(
                    method: "POST",
                    path: "/mcp",
                    headers: ["Authorization": "Bearer \(model.token)"],
                    body: body
                )
            )
            #expect(response.statusCode == 200)
            let root = try #require(try MCPTestSupport.decode(response).objectValue)
            return try #require(root["result"]?.objectValue)
        }

        let created = try await invoke(
            id: 1,
            name: "create_register_bin",
            arguments: ["name": .string("  MCP Made  ")]
        )
        #expect(created["isError"]?.boolValue == false)
        let createdSummary = try #require(created["structuredContent"]?.objectValue)
        #expect(createdSummary["name"]?.stringValue == "MCP Made")
        let boardIDString = try #require(createdSummary["id"]?.stringValue)
        let boardID = try #require(UUID(uuidString: boardIDString))
        #expect(reloadCount == 1)
        #expect(syncCount == 1)

        let registerID = UUID()
        _ = try MCPTestSupport.saveRegister(
            id: registerID,
            boardID: historyID,
            text: "Hook me",
            entryTime: base,
            in: store
        )
        let moved = try await invoke(
            id: 2,
            name: "move_register",
            arguments: [
                "register_id": .string(registerID.uuidString),
                "register_bin_id": .string(boardID.uuidString),
            ]
        )
        #expect(moved["isError"]?.boolValue == false)
        let movedSummary = try #require(moved["structuredContent"]?.objectValue)
        #expect(movedSummary["registerBin"]?.objectValue?["id"]?.stringValue == boardID.uuidString)
        #expect(date(from: movedSummary["entry_time"]) == now)
        #expect(reloadCount == 2)
        #expect(syncCount == 2)

        let locked = try MCPTestSupport.saveBoard(
            name: "Locked",
            color: .red,
            order: 2,
            in: store
        )
        access.lockedBoardIDs.insert(locked.id)
        let rejected = try await invoke(
            id: 3,
            name: "move_register",
            arguments: [
                "register_id": .string(registerID.uuidString),
                "register_bin_id": .string(locked.id.uuidString),
            ]
        )
        #expect(rejected["isError"]?.boolValue == true)
        #expect(rejected["structuredContent"] == nil)
        let content = try #require(rejected["content"]?.arrayValue)
        #expect(content.first?.objectValue?["text"]?.stringValue == "Bin not found")
        #expect(reloadCount == 2)
        #expect(syncCount == 2)

        let blank = try await invoke(
            id: 4,
            name: "create_register_bin",
            arguments: ["name": .string("   ")]
        )
        #expect(blank["isError"]?.boolValue == true)
        let blankContent = try #require(blank["content"]?.arrayValue)
        #expect(blankContent.first?.objectValue?["text"]?.stringValue == "Name cannot be blank")
        #expect(reloadCount == 2)
        #expect(syncCount == 2)
    }
}
