import Foundation
import Testing

@testable import Put

struct SharedRegisterSearchTests {
    @Test(arguments: [true, false])
    func externalSearchWaitsForBackfillAndMatchesOverlay(mcpFirst: Bool) async throws {
        let store = try IntentFixtures.makeStore()
        let id = UUID()
        try SearchBackfillFixtures.insertLegacy(
            into: store, id: id, text: "Résumé [v1]", entryTime: IntentFixtures.baseTime
        )
        try store.context.save()
        let access = FakeRegisterBinAccess()
        let intents = PutIntentService(store: store, access: access)
        let mcp = PutMCPToolService(store: store, access: access)
        let query = "RESUME ["
        func mcpIDs() async throws -> [String] {
            let response = try await mcp.callTool(
                name: "search_registers", arguments: ["query": .string(query)]
            )
            return try #require(response.objectValue?["registers"]?.arrayValue).compactMap {
                $0.objectValue?["id"]?.stringValue
            }
        }
        if mcpFirst {
            #expect(try await mcpIDs() == [id.uuidString])
        } else {
            #expect(try await intents.searchRegisters(query: query).map(\.id) == [id])
        }
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        let loader = SwiftDataRegisterLoader(container: store.container, search: store.search)
        let result = try await loader.summaries(
            onRegisterBin: RegisterBinIdentifiers.clipboardHistory, matching: query
        )
        #expect(result.visible.map(\.id) == [id])
        #expect(try await intents.searchRegisters(query: query).map(\.id) == [id])
        #expect(try await mcpIDs() == [id.uuidString])
    }

    @Test(arguments: [true, false])
    func accessIsRecheckedAfterSearchSuspends(useMCP: Bool) async throws {
        let store = try IntentFixtures.makeStore()
        let date = IntentFixtures.baseTime
        let board = try store.createRegisterBin(name: "Work", color: .blue, at: date)
        try SearchBackfillFixtures.insertLegacy(
            into: store, id: UUID(), registerBinID: board.id, text: "Private", entryTime: date
        )
        try store.context.save()
        let gate = BackfillGate()
        store.search = SwiftDataRegisterSearch(
            container: store.container, observer: { _ in try await gate.pause() }
        )
        let access = FakeRegisterBinAccess()
        let task = Task {
            if useMCP {
                let mcp = PutMCPToolService(store: store, access: access)
                let result = try await mcp.callTool(
                    name: "search_registers", arguments: ["query": .string("private")]
                )
                return try #require(result.objectValue?["registers"]?.arrayValue).count
            }
            let intents = PutIntentService(store: store, access: access)
            return try await intents.searchRegisters(query: "private").count
        }
        await gate.waitUntilEntered()
        access.lockedBoardIDs.insert(board.id)
        await gate.release()
        #expect(try await task.value == 0)
    }
}
