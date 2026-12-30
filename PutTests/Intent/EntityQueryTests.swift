import AppIntents
import Foundation
import Testing

@testable import Put

struct EntityQueryTests {
    @Test func putboardEntityMapsSnapshotAndQueriesAccessiblePutboardsInOrder() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let services = PutAppServices(store: store, access: access)
        let work = try store.createPutboard(
            name: "Café Work",
            color: .blue,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createPutboard(
            name: "Secret",
            color: .red,
            at: IntentFixtures.baseTime
        )
        access.lockedBoardIDs.insert(locked.id)
        let query = PutboardEntityQuery(services: services)

        let all = try await query.suggestedEntities()
        #expect(all.map(\.id) == [PutboardIdentifiers.clipboardHistory, work.id])
        let history = try #require(all.first)
        #expect(history.name == "Clipboard History")
        #expect(history.isClipboardHistory)
        #expect(history.colorName == PutboardPalette.gray.rawValue)
        let workEntity = try #require(all.last)
        #expect(workEntity.name == "Café Work")
        #expect(workEntity.colorName == PutboardPalette.blue.rawValue)
        #expect(!workEntity.isClipboardHistory)
        #expect(workEntity.colorDisplayName == "Blue")
        let workDisplay = workEntity.displayRepresentation
        #expect(String(localized: workDisplay.title) == "Café Work")
        #expect(workDisplay.subtitle.map { String(localized: $0) } == "Blue Putboard")
        #expect(workDisplay.image == .init(systemName: "clipboard.fill"))

        let selected = try await query.entities(
            for: [work.id, locked.id, UUID()]
        )
        #expect(selected.map(\.id) == [work.id])
        let ordered = try await query.entities(
            for: [work.id, PutboardIdentifiers.clipboardHistory]
        )
        #expect(ordered.map(\.id) == [PutboardIdentifiers.clipboardHistory, work.id])

        let accented = try await query.entities(matching: "cafe")
        #expect(accented.map(\.id) == [work.id])
        let caseInsensitive = try await query.entities(matching: "WORK")
        #expect(caseInsensitive.map(\.id) == [work.id])
        let empty = try await query.entities(matching: "")
        #expect(empty.map(\.id) == [PutboardIdentifiers.clipboardHistory, work.id])
        let missing = try await query.entities(matching: "nothing matches")
        #expect(missing.isEmpty)
    }

    @Test func registerEntityExposesReadableMetadataWithoutPayloads() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let services = PutAppServices(store: store, access: access)
        let work = try store.createPutboard(
            name: "Work",
            color: .green,
            at: IntentFixtures.baseTime
        )
        let locked = try store.createPutboard(
            name: "Locked",
            color: .gray,
            at: IntentFixtures.baseTime
        )
        access.lockedBoardIDs.insert(locked.id)
        let textID = UUID()
        let imageID = UUID()
        let lockedID = UUID()
        let entered = IntentFixtures.baseTime.addingTimeInterval(10)
        try IntentFixtures.saveRegister(
            in: store,
            id: textID,
            on: work.id,
            kind: .text,
            text: "  First line\n second   line  ",
            sourceAppName: "Notes",
            entryTime: entered
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: imageID,
            on: PutboardIdentifiers.clipboardHistory,
            kind: .image,
            localPayload: Data([0x89, 0x50, 0x4E, 0x47]),
            isSyncEligible: false,
            entryTime: IntentFixtures.baseTime
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: lockedID,
            on: locked.id,
            kind: .text,
            text: "secret",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(50)
        )
        let query = RegisterEntityQuery(services: services)

        let entities = try await query.entities(
            for: [textID, lockedID, UUID(), textID]
        )
        let textEntity = try #require(entities.first)
        #expect(entities.map(\.id) == [textID])
        #expect(textEntity.kind == .text)
        #expect(textEntity.summary == "First line second line")
        #expect(textEntity.sourceAppName == "Notes")
        #expect(textEntity.putboardName == "Work")
        #expect(textEntity.entryTime == entered)
        #expect(textEntity.captureTime == entered)

        let imageEntities = try await query.entities(for: [imageID])
        let imageEntity = try #require(imageEntities.first)
        #expect(imageEntity.kind == .image)
        #expect(imageEntity.summary == "Image")
        #expect(imageEntity.putboardName == "Clipboard History")
        #expect(!imageEntity.summary.contains("PNG"))
    }

    @Test func registerQueryFiltersLockedAndSupportsCaseDiacriticSearchAndBounds()
        async throws
    {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let services = PutAppServices(store: store, access: access)
        let work = try store.createPutboard(
            name: "Work",
            color: .purple,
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
            text: "Résumé secret",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(100)
        )
        let query = RegisterEntityQuery(services: services)

        let all = try await query.entities(matching: "")
        #expect(all.map(\.id) == [accentedID, plainID])
        let search = try await query.entities(matching: "resume")
        #expect(search.map(\.id) == [accentedID, plainID])
        let accented = try await query.entities(matching: "RÉSUMÉ")
        #expect(accented.map(\.id) == [accentedID, plainID])
        let unique = try await query.entities(matching: "final")
        #expect(unique.map(\.id) == [accentedID])

        let suggested = try await query.suggestedEntities()
        #expect(suggested.map(\.id) == [accentedID, plainID])

        var expectedNewestIDs: [UUID] = []
        for index in 0..<25 {
            let id = UUID()
            expectedNewestIDs.append(id)
            try IntentFixtures.saveRegister(
                in: store,
                id: id,
                on: work.id,
                text: "Bulk \(index)",
                entryTime: IntentFixtures.baseTime.addingTimeInterval(Double(1_000 + index))
            )
        }
        let bounded = try await query.suggestedEntities()
        #expect(bounded.count == RegisterEntityQuery.suggestedLimit)
        #expect(bounded.first?.id == expectedNewestIDs.last)
        #expect(bounded.last?.id == expectedNewestIDs[5])
    }

    @Test func registerEntityDisplayNamesIncludeKindSnippetAndPutboard() async throws {
        let store = try IntentFixtures.makeStore()
        let services = PutAppServices(store: store)
        let work = try store.createPutboard(
            name: "Links",
            color: .orange,
            at: IntentFixtures.baseTime
        )
        let linkID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: linkID,
            on: work.id,
            kind: .link,
            text: "https://example.com/path",
            entryTime: IntentFixtures.baseTime
        )
        let query = RegisterEntityQuery(services: services)
        let entity = try #require(try await query.entities(for: [linkID]).first)
        let display = entity.displayRepresentation
        #expect(String(localized: display.title) == "Link · https://example.com/path")
        #expect(display.subtitle.map { String(localized: $0) } == "Links")
        #expect(display.image == .init(systemName: "link"))
    }

    @Test func latestIntentMapsEntitiesAndRejectsLockedPutboardEntity() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakePutboardAccess()
        let services = PutAppServices(store: store, access: access)
        let locked = try store.createPutboard(
            name: "Locked",
            color: .red,
            at: IntentFixtures.baseTime
        )
        access.lockedBoardIDs.insert(locked.id)
        let linkID = UUID()
        let textID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: linkID,
            on: PutboardIdentifiers.clipboardHistory,
            kind: .link,
            text: "https://example.com",
            sourceAppName: "Safari",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: textID,
            on: PutboardIdentifiers.clipboardHistory,
            kind: .text,
            text: "newer text",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(30)
        )
        try IntentFixtures.saveRegister(
            in: store,
            on: locked.id,
            text: "locked newest",
            entryTime: IntentFixtures.baseTime.addingTimeInterval(100)
        )

        let latestLink = try #require(
            try await GetLatestRegisterIntent.resolve(
                kind: .link,
                putboard: nil,
                services: services
            )
        )
        #expect(latestLink.id == linkID)
        #expect(latestLink.putboardName == "Clipboard History")
        #expect(latestLink.sourceAppName == "Safari")
        let noImage = try await GetLatestRegisterIntent.resolve(
            kind: .image,
            putboard: nil,
            services: services
        )
        #expect(noImage == nil)
        let unlockedBoardEntity = PutboardEntity(
            snapshot: PutboardSnapshot.clipboardHistory()
        )
        let latestAny = try await GetLatestRegisterIntent.resolve(
            kind: .any,
            putboard: unlockedBoardEntity,
            services: services
        )
        #expect(latestAny?.id == textID)
        let lockedEntity = PutboardEntity(
            snapshot: try #require(try store.putboard(id: locked.id))
        )
        await #expect(
            throws: PutIntentError.putboardInaccessible(locked.id)
        ) {
            try await GetLatestRegisterIntent.resolve(
                kind: .any,
                putboard: lockedEntity,
                services: services
            )
        }
    }

    @Test func shortcutsProviderRegistersFoundationIntentsAndKindOptions() {
        #expect(PutAppShortcuts.appShortcuts.count == 2)
        #expect(RegisterKindOption.allCases.count == 6)
        #expect(RegisterKindOption.any.registerKind == nil)
        #expect(RegisterKindOption.richText.registerKind == .richText)
        #expect(RegisterKindOption.caseDisplayRepresentations[.files] == "Files")
    }
}
