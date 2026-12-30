import Foundation
import Testing

@testable import Put

struct PutIntentServiceTests {
    @Test func latestOrdersByEntryTimeThenRegisterBinOrderThenID() async throws {
        let store = try IntentFixtures.makeStore()
        let boardA = try store.createRegisterBin(
            name: "A",
            color: .red,
            at: IntentFixtures.baseTime
        )
        let boardB = try store.createRegisterBin(
            name: "B",
            color: .blue,
            at: IntentFixtures.baseTime
        )
        let idA1 = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
        let idA2 = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
        let idB1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let historyID = RegisterBinIdentifiers.clipboardHistory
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

    @Test func latestFiltersByKindAndRegisterBin() async throws {
        let store = try IntentFixtures.makeStore()
        let work = try store.createRegisterBin(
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
            on: RegisterBinIdentifiers.clipboardHistory,
            kind: .link,
            text: "https://example.com",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: textID,
            on: RegisterBinIdentifiers.clipboardHistory,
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
        #expect(try await service.latestRegister(registerBinID: work.id)?.id == customTextID)
        #expect(
            try await service.latestRegister(
                kind: .text,
                registerBinID: RegisterBinIdentifiers.clipboardHistory
            )?.id == textID
        )
        #expect(try await service.latestRegister(kind: .link, registerBinID: work.id) == nil)
    }

    @Test func latestExcludesLockedRegisterBinsAndErrorsForInaccessibleRequest() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakeRegisterBinAccess()
        let accessible = try store.createRegisterBin(
            name: "Accessible",
            color: .red,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createRegisterBin(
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
        #expect(try service.accessibleRegisterBins().map(\.id) == [
            RegisterBinIdentifiers.clipboardHistory, accessible.id,
        ])
        await #expect(
            throws: PutIntentError.registerBinInaccessible(locked.id)
        ) {
            try await service.latestRegister(registerBinID: locked.id)
        }
        await #expect(throws: PutIntentError.registerBinInaccessible(locked.id)) {
            try await service.latestRegister(kind: .text, registerBinID: locked.id)
        }
        let lockedRegisterID = try #require(
            try store.registers().first { $0.registerBinID == locked.id }?.id
        )
        #expect(try service.accessibleRegister(id: lockedRegisterID) == nil)

        let missingID = UUID()
        await #expect(throws: PutIntentError.registerBinNotFound(missingID)) {
            try await service.latestRegister(registerBinID: missingID)
        }
        #expect(
            PutIntentError.registerBinInaccessible(locked.id).errorDescription?.isEmpty == false
        )
        #expect(
            PutIntentError.registerBinInaccessible(locked.id).errorDescription?
                .localizedCaseInsensitiveContains("locked") == true
        )
        #expect(
            PutIntentError.registerBinNotFound(missingID).errorDescription?
                .localizedCaseInsensitiveContains("no longer exists") == true
        )
    }

    @Test func matchingRegistersUsesExistingSearchSemanticsAndAccessibility() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakeRegisterBinAccess()
        let work = try store.createRegisterBin(
            name: "Work",
            color: .blue,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createRegisterBin(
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
            on: RegisterBinIdentifiers.clipboardHistory,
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
