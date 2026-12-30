import Foundation
import Testing

@testable import Put

struct PutIntentServiceTests {
    @Test func latestOrdersByEntryTimeThenPutboardOrderThenID() async throws {
        let store = try IntentFixtures.makeStore()
        let boardA = try store.createPutboard(
            name: "A",
            color: .red,
            at: IntentFixtures.baseTime
        )
        let boardB = try store.createPutboard(
            name: "B",
            color: .blue,
            at: IntentFixtures.baseTime
        )
        let idA1 = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
        let idA2 = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
        let idB1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let historyID = PutboardIdentifiers.clipboardHistory
        try IntentFixtures.saveRegister(
            in: store,
            on: historyID,
            text: "oldest",
            entryTime: IntentFixtures.baseTime
        )
        try IntentFixtures.saveRegister(
            in: store,
            on: historyID,
            text: "no entry time",
            entryTime: nil
        )
        let tie = IntentFixtures.baseTime.addingTimeInterval(10)
        try IntentFixtures.saveRegister(
            in: store,
            id: idA1,
            on: boardA.id,
            text: "A1",
            entryTime: tie
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: idA2,
            on: boardA.id,
            text: "A2",
            entryTime: tie
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: idB1,
            on: boardB.id,
            text: "B1",
            entryTime: tie
        )

        let service = PutIntentService(store: store)
        #expect(try await service.latestRegister()?.id == idA1)
        try store.deleteRegister(id: idA1)
        #expect(try await service.latestRegister()?.id == idA2)
        try store.deleteRegister(id: idA2)
        #expect(try await service.latestRegister()?.id == idB1)

        let later = tie.addingTimeInterval(5)
        let newestID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: newestID,
            on: historyID,
            text: "newest",
            entryTime: later
        )
        #expect(try await service.latestRegister()?.id == newestID)
    }

    @Test func latestFiltersByKindAndPutboard() async throws {
        let store = try IntentFixtures.makeStore()
        let work = try store.createPutboard(
            name: "Work",
            color: .green,
            at: IntentFixtures.baseTime
        )
        let linkID = UUID()
        let textID = UUID()
        let customTextID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: linkID,
            on: PutboardIdentifiers.clipboardHistory,
            kind: .link,
            text: "https://example.com",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: textID,
            on: PutboardIdentifiers.clipboardHistory,
            kind: .text,
            text: "latest text",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: customTextID,
            on: work.id,
            kind: .text,
            text: "custom text",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(5)
        )

        let service = PutIntentService(store: store)
        #expect(try await service.latestRegister()?.id == textID)
        #expect(try await service.latestRegister(kind: .link)?.id == linkID)
        #expect(try await service.latestRegister(kind: .text)?.id == textID)
        #expect(try await service.latestRegister(kind: .image) == nil)
        #expect(try await service.latestRegister(putboardID: work.id)?.id == customTextID)
        #expect(
            try await service.latestRegister(
                kind: .text,
                putboardID: PutboardIdentifiers.clipboardHistory
            )?.id == textID
        )
        #expect(try await service.latestRegister(kind: .link, putboardID: work.id) == nil)
    }

    @Test func latestExcludesLockedPutboardsAndErrorsForInaccessibleRequest() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let accessible = try store.createPutboard(
            name: "Accessible",
            color: .red,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createPutboard(
            name: "Locked",
            color: .orange,
            at: IntentFixtures.baseTime
        )
        access.lockedBoardIDs.insert(locked.id)
        try IntentFixtures.saveRegister(
            in: store,
            on: accessible.id,
            text: "accessible",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
        )
        try IntentFixtures.saveRegister(
            in: store,
            on: locked.id,
            text: "secret",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
        )
        let service = PutIntentService(store: store, access: access)

        #expect(try await service.latestRegister()?.text == "accessible")
        #expect(try service.accessiblePutboards().map(\.id) == [
            PutboardIdentifiers.clipboardHistory, accessible.id,
        ])
        await #expect(
            throws: PutIntentError.putboardInaccessible(locked.id)
        ) {
            try await service.latestRegister(putboardID: locked.id)
        }
        await #expect(throws: PutIntentError.putboardInaccessible(locked.id)) {
            try await service.latestRegister(kind: .text, putboardID: locked.id)
        }
        let lockedRegisterID = try #require(
            try store.registers().first { $0.putboardID == locked.id }?.id
        )
        #expect(try service.accessibleRegister(id: lockedRegisterID) == nil)

        let missingID = UUID()
        await #expect(throws: PutIntentError.putboardNotFound(missingID)) {
            try await service.latestRegister(putboardID: missingID)
        }
        #expect(
            PutIntentError.putboardInaccessible(locked.id).errorDescription?.isEmpty == false
        )
        #expect(
            PutIntentError.putboardInaccessible(locked.id).errorDescription?
                .localizedCaseInsensitiveContains("locked") == true
        )
        #expect(
            PutIntentError.putboardNotFound(missingID).errorDescription?
                .localizedCaseInsensitiveContains("no longer exists") == true
        )
    }

    @Test func matchingRegistersUsesExistingSearchSemanticsAndAccessibility() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let work = try store.createPutboard(
            name: "Work",
            color: .blue,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createPutboard(
            name: "Locked",
            color: .gray,
            at: IntentFixtures.baseTime
        )
        access.lockedBoardIDs.insert(locked.id)
        let accentedID = UUID()
        let plainID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: plainID,
            on: work.id,
            text: "Resume draft",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(5)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: accentedID,
            on: PutboardIdentifiers.clipboardHistory,
            text: "Résumé final",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
        )
        try IntentFixtures.saveRegister(
            in: store,
            on: locked.id,
            text: "Résumé locked",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
        )
        let service = PutIntentService(store: store, access: access)

        #expect(try await service.matchingRegisters(matching: "resume").map(\.id) == [
            accentedID, plainID,
        ])
        #expect(try await service.matchingRegisters(matching: "RÉSUMÉ").map(\.id) == [
            accentedID, plainID,
        ])
        #expect(try await service.matchingRegisters(matching: "final").map(\.id) == [accentedID])
        #expect(
            try await service.matchingRegisters(matching: "").map(\.id) == [accentedID, plainID]
        )
        #expect(try await service.matchingRegisters(matching: "not present").isEmpty)
    }
}
