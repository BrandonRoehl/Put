import Foundation
import Testing

@testable import Put

private struct IntentSaveFailure: Error {}

struct SearchCreateIntentTests {
    private let historyID = RegisterBinIdentifiers.clipboardHistory
    private let base = IntentFixtures.baseTime

    @Test func searchFiltersByQueryKindRegisterBinAndExcludesLockedBoards() async throws {
        let store = try IntentFixtures.makeStore()
        let access = FakeRegisterBinAccess()
        let work = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        let locked = try store.createRegisterBin(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)

        let accentedID = UUID()
        let plainID = UUID()
        let linkID = UUID()
        let lockedID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: accentedID,
            on: historyID,
            text: "Résumé final",
            entryTime: base.addingTimeInterval(10)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: plainID,
            on: work.id,
            text: "Resume draft",
            entryTime: base.addingTimeInterval(5)
        )
        let linkSnapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.url,
                            data: Data("https://example.com/resume".utf8)
                        )
                    ]
                )
            ]
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: linkID,
            on: work.id,
            kind: .link,
            snapshotPayload: try JSONEncoder().encode(linkSnapshot),
            entryTime: base.addingTimeInterval(15)
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: lockedID,
            on: locked.id,
            text: "Resume secret",
            entryTime: base.addingTimeInterval(100)
        )
        let service = PutIntentService(store: store, access: access, now: { self.base })

        #expect(
            try await service.searchRegisters(query: "resume").map(\.id)
                == [linkID, accentedID, plainID]
        )
        #expect(
            try await service.searchRegisters(query: "RÉSUMÉ").map(\.id)
                == [linkID, accentedID, plainID]
        )
        #expect(try await service.searchRegisters(query: "final").map(\.id) == [accentedID])
        #expect(
            try await service.searchRegisters(query: "resume", kind: .link).map(\.id) == [linkID]
        )
        #expect(
            try await service.searchRegisters(query: "resume", registerBinID: work.id).map(\.id)
                == [linkID, plainID]
        )
        #expect(
            try await service.searchRegisters(
                query: "resume",
                kind: .text,
                registerBinID: work.id
            ).map(\.id) == [plainID]
        )
        #expect(try await service.searchRegisters(query: "secret").isEmpty)

        let lockedIDForError = locked.id
        await #expect(throws: PutIntentError.registerBinInaccessible(lockedIDForError)) {
            try await service.searchRegisters(query: "resume", registerBinID: lockedIDForError)
        }
        let missingID = UUID()
        await #expect(throws: PutIntentError.registerBinNotFound(missingID)) {
            try await service.searchRegisters(query: "resume", registerBinID: missingID)
        }
    }

    @Test func searchOrdersNewestEnteredAndBoundsLimit() async throws {
        let store = try IntentFixtures.makeStore()
        let service = PutIntentService(store: store, now: { self.base })
        var savedIDs: [UUID] = []
        for index in 0..<55 {
            let id = UUID()
            savedIDs.append(id)
            try IntentFixtures.saveRegister(
                in: store,
                id: id,
                on: historyID,
                text: "Needle \(index)",
                entryTime: base.addingTimeInterval(Double(index))
            )
        }
        let tieDate = base.addingTimeInterval(1_000)
        let tieHighID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let tieLowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        try IntentFixtures.saveRegister(
            in: store,
            id: tieHighID,
            on: historyID,
            text: "Needle tie high",
            entryTime: tieDate
        )
        try IntentFixtures.saveRegister(
            in: store,
            id: tieLowID,
            on: historyID,
            text: "Needle tie low",
            entryTime: tieDate
        )

        let defaultResults = try await service.searchRegisters(query: "needle")
        #expect(defaultResults.count == PutIntentService.defaultSearchLimit)
        #expect(defaultResults.first?.id == tieLowID)
        #expect(defaultResults[1].id == tieHighID)
        #expect(defaultResults.dropFirst(2).map(\.id) == Array(savedIDs.suffix(8).reversed()))
        #expect(
            try await service.searchRegisters(query: "needle", limit: 2).map(\.id)
                == [tieLowID, tieHighID]
        )
        #expect(try await service.searchRegisters(query: "needle", limit: 0).isEmpty)
        #expect(try await service.searchRegisters(query: "needle", limit: -5).isEmpty)
        let capped = try await service.searchRegisters(query: "needle", limit: 100)
        #expect(capped.count == PutIntentService.maximumSearchLimit)
        #expect(capped.first?.id == tieLowID)
    }

    @Test func createTextRegisterBuildsCompleteSnapshotAdmitsAndRefreshes() throws {
        let store = try IntentFixtures.makeStore()
        let timestamp = base.addingTimeInterval(42)
        let service = PutIntentService(store: store, now: { timestamp })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        let text = "  Hello\nworld ✅ "
        let register = try service.createTextRegister(text: text)
        #expect(register.kind == .text)
        #expect(register.text == text)
        #expect(register.registerBinID == historyID)
        #expect(register.captureTime == timestamp)
        #expect(register.entryTime == timestamp)
        #expect(register.updatedAt == timestamp)
        #expect(register.isSyncEligible)
        #expect(register.isProjectionEligible)
        #expect(register.localPayload == nil)
        #expect(register.localMetadataPayload == nil)

        let snapshot = try #require(register.capturedSnapshot)
        #expect(snapshot == .plainText(text))
        #expect(snapshot.items.count == 1)
        #expect(
            snapshot.items[0].representations == [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data(text.utf8)
                )
            ]
        )
        #expect(try store.register(id: register.id) == register)
        #expect(try store.fetchRegister(id: register.id)?.searchableText?.contains("Hello") == true)
        let projection = try store.projectionSnapshot()
        #expect(projection.registers.map(\.id) == [register.id])
        #expect(projection.registers.first?.kind == .text)
        #expect(projection.registers.first?.payloadData == register.syncSafeSnapshotPayload)
        #expect(refreshCount == 1)

        let urlLikeText = "https://example.com"
        let textRegister = try service.createTextRegister(text: urlLikeText)
        #expect(textRegister.kind == .text)
        #expect(textRegister.text == urlLikeText)
        #expect(refreshCount == 2)
    }

    @Test func createTextRegisterRejectsInvalidInputAndInaccessibleTargets() throws {
        let store = try IntentFixtures.makeStore()
        let access = FakeRegisterBinAccess()
        let locked = try store.createRegisterBin(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)
        let service = PutIntentService(store: store, access: access, now: { self.base })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        for text in ["", "   ", "\n\t  "] {
            #expect(throws: PutIntentError.blankText) {
                try service.createTextRegister(text: text)
            }
        }
        let lockedID = locked.id
        #expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
            try service.createTextRegister(text: "hello", registerBinID: lockedID)
        }
        let missingID = UUID()
        #expect(throws: PutIntentError.registerBinNotFound(missingID)) {
            try service.createTextRegister(text: "hello", registerBinID: missingID)
        }
        #expect(try store.registers().isEmpty)
        #expect(refreshCount == 0)

        let custom = try store.createRegisterBin(name: "Custom", color: .green, at: base)
        let register = try service.createTextRegister(text: "custom target", registerBinID: custom.id)
        #expect(register.registerBinID == custom.id)
        #expect(try store.register(id: register.id)?.registerBinID == custom.id)
        #expect(refreshCount == 1)
    }

    @Test func createTextRegisterDefaultsToHistoryAndAppliesCapacityEviction() throws {
        let store = try IntentFixtures.makeStore()
        try store.setSetting("2", forKey: HistoryCapacity.settingKey)
        let custom = try store.createRegisterBin(name: "Keep", color: .blue, at: base)
        let oldID = UUID()
        try IntentFixtures.saveRegister(
            in: store,
            id: oldID,
            on: historyID,
            text: "old",
            entryTime: base
        )
        let middle = try IntentFixtures.saveRegister(
            in: store,
            on: historyID,
            text: "middle",
            entryTime: base.addingTimeInterval(1)
        )
        try IntentFixtures.saveRegister(
            in: store,
            on: custom.id,
            text: "custom",
            entryTime: base
        )

        let now = base.addingTimeInterval(2)
        let service = PutIntentService(store: store, now: { now })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }
        let created = try service.createTextRegister(text: "new")

        #expect(created.registerBinID == historyID)
        #expect(created.entryTime == now)
        #expect(try store.register(id: oldID) == nil)
        #expect(try store.clipboardHistoryRegisters().map(\.id) == [created.id, middle.id])
        #expect(try store.registers(onRegisterBin: custom.id).count == 1)
        #expect(refreshCount == 1)
    }

    @Test func createLinkRegisterEncodesURLSnapshotAndRefreshes() throws {
        let store = try IntentFixtures.makeStore()
        let custom = try store.createRegisterBin(name: "Links", color: .orange, at: base)
        let timestamp = base.addingTimeInterval(100)
        let service = PutIntentService(store: store, now: { timestamp })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }
        let url = try #require(URL(string: "https://example.com/Path?x=1#frag"))

        let register = try service.createLinkRegister(url: url)
        #expect(register.kind == .link)
        #expect(register.text == url.absoluteString)
        #expect(register.registerBinID == historyID)
        #expect(register.captureTime == timestamp)
        #expect(register.entryTime == timestamp)
        #expect(register.updatedAt == timestamp)
        #expect(register.isSyncEligible)
        #expect(register.isProjectionEligible)
        #expect(register.localPayload == nil)
        #expect(register.localMetadataPayload == nil)

        let snapshot = try #require(register.capturedSnapshot)
        #expect(snapshot.registerKind == .link)
        #expect(snapshot.plainTextProjection == url.absoluteString)
        #expect(snapshot.items.count == 1)
        #expect(
            snapshot.items[0].representations == [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data(url.absoluteString.utf8)
                )
            ]
        )
        #expect(try store.register(id: register.id) == register)
        let projection = try store.projectionSnapshot()
        #expect(projection.registers.map(\.id) == [register.id])
        #expect(projection.registers.first?.kind == .link)
        #expect(projection.registers.first?.payloadData == register.syncSafeSnapshotPayload)
        #expect(refreshCount == 1)

        let customRegister = try service.createLinkRegister(url: url, registerBinID: custom.id)
        #expect(customRegister.registerBinID == custom.id)
        #expect(
            try store.fetchRegister(id: customRegister.id)?.searchableText?
                .contains("example.com") == true
        )
        #expect(refreshCount == 2)
    }

    @Test func createLinkRegisterRejectsBlankRelativeFileAndMalformedURLs() throws {
        let store = try IntentFixtures.makeStore()
        let service = PutIntentService(store: store, now: { self.base })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        let invalidStrings: [(String, PutIntentError)] = [
            ("", .blankURL),
            ("   \n", .blankURL),
            ("relative/path", .relativeURL),
            ("example.com", .relativeURL),
            ("file:///tmp/note.txt", .fileURLNotAllowed),
            ("https://", .invalidURL),
            ("custom:", .invalidURL),
        ]
        for (raw, expected) in invalidStrings {
            #expect(throws: expected) {
                try service.createLinkRegister(urlString: raw)
            }
        }
        let relative = try #require(URL(string: "relative/path"))
        #expect(throws: PutIntentError.relativeURL) {
            try service.createLinkRegister(url: relative)
        }
        let whitespace = try #require(URL(string: "   "))
        #expect(throws: PutIntentError.blankURL) {
            try service.createLinkRegister(url: whitespace)
        }
        let fileURL = URL(fileURLWithPath: "/tmp/note.txt")
        #expect(throws: PutIntentError.fileURLNotAllowed) {
            try service.createLinkRegister(url: fileURL)
        }
        for error in [
            PutIntentError.blankURL, .relativeURL, .fileURLNotAllowed, .invalidURL,
        ] {
            #expect(error.errorDescription?.isEmpty == false)
        }
        #expect(try store.registers().isEmpty)
        #expect(refreshCount == 0)
    }

    @Test func failedCreateIntentsSurfaceStorageFailureWithoutRefreshOrSave() throws {
        let store = try IntentFixtures.makeStore()
        let service = PutIntentService(store: store, now: { self.base })
        var refreshCount = 0
        service.onStoreMutated = { refreshCount += 1 }

        store.injectedSaveFailure = IntentSaveFailure()
        #expect(throws: PutIntentError.storageFailure) {
            try service.createTextRegister(text: "failed text")
        }
        #expect(refreshCount == 0)
        #expect(try store.registers().isEmpty)

        store.injectedSaveFailure = IntentSaveFailure()
        #expect(throws: PutIntentError.storageFailure) {
            try service.createLinkRegister(urlString: "https://example.com")
        }
        #expect(refreshCount == 0)
        #expect(try store.registers().isEmpty)
    }

    @Test func searchAndCreateIntentResolversUseSharedServicesAndRefreshHooks() async throws {
        let store = try StorageFixtures.makeStore()
        let timestamp = base.addingTimeInterval(7)
        let services = PutAppServices(store: store, now: { timestamp })
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )

        let empty = try await SearchRegistersIntent.resolve(
            query: "anything",
            registerBin: nil,
            kind: .any,
            services: services
        )
        #expect(empty.isEmpty)
        #expect(services.isPrepared)
        #expect(reloadCount == 0)
        #expect(syncCount == 0)

        let work = try store.createRegisterBin(name: "Work", color: .purple, at: base)
        let workEntity = RegisterBinEntity(snapshot: work)
        let textEntity = try CreateTextRegisterIntent.resolve(
            text: "Roadmap résumé",
            registerBin: nil,
            services: services
        )
        #expect(textEntity.kind == .text)
        #expect(textEntity.registerBinName == "Clipboard History")
        #expect(textEntity.summary == "Roadmap résumé")
        #expect(textEntity.captureTime == timestamp)
        #expect(textEntity.entryTime == timestamp)
        #expect(reloadCount == 1)
        #expect(syncCount == 1)

        let url = try #require(URL(string: "https://example.com/roadmap"))
        let linkEntity = try CreateLinkRegisterIntent.resolve(
            url: url,
            registerBin: workEntity,
            services: services
        )
        #expect(linkEntity.kind == .link)
        #expect(linkEntity.registerBinName == "Work")
        #expect(linkEntity.summary == url.absoluteString)
        #expect(linkEntity.entryTime == timestamp)
        #expect(reloadCount == 2)
        #expect(syncCount == 2)

        let all = try await SearchRegistersIntent.resolve(
            query: "roadmap",
            registerBin: nil,
            kind: .any,
            services: services
        )
        #expect(all.map(\.id) == [textEntity.id, linkEntity.id])
        let linksOnly = try await SearchRegistersIntent.resolve(
            query: "roadmap",
            registerBin: nil,
            kind: .link,
            services: services
        )
        #expect(linksOnly.map(\.id) == [linkEntity.id])
        let workOnly = try await SearchRegistersIntent.resolve(
            query: "roadmap",
            registerBin: workEntity,
            kind: .any,
            services: services
        )
        #expect(workOnly.map(\.id) == [linkEntity.id])
        let limited = try await SearchRegistersIntent.resolve(
            query: "roadmap",
            registerBin: nil,
            kind: .any,
            limit: 1,
            services: services
        )
        #expect(limited.map(\.id) == [textEntity.id])
    }

    @Test func createIntentFailuresDoNotRefreshOrSave() throws {
        let store = try StorageFixtures.makeStore()
        let services = PutAppServices(store: store, now: { self.base })
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )

        #expect(throws: PutIntentError.blankText) {
            try CreateTextRegisterIntent.resolve(
                text: "   ",
                registerBin: nil,
                services: services
            )
        }
        let relative = try #require(URL(string: "relative/path"))
        #expect(throws: PutIntentError.relativeURL) {
            try CreateLinkRegisterIntent.resolve(
                url: relative,
                registerBin: nil,
                services: services
            )
        }
        store.injectedSaveFailure = IntentSaveFailure()
        #expect(throws: PutIntentError.storageFailure) {
            try CreateTextRegisterIntent.resolve(
                text: "save fails",
                registerBin: nil,
                services: services
            )
        }
        #expect(try store.registers().isEmpty)
        #expect(services.isPrepared)
        #expect(reloadCount == 0)
        #expect(syncCount == 0)
    }

    @Test func searchAndCreateIntentsRejectLockedRegisterBinTargets() async throws {
        let store = try StorageFixtures.makeStore()
        let access = FakeRegisterBinAccess()
        let services = PutAppServices(store: store, access: access, now: { self.base })
        try services.prepare()
        let locked = try store.createRegisterBin(name: "Locked", color: .red, at: base)
        access.lockedBoardIDs.insert(locked.id)
        let lockedEntity = RegisterBinEntity(snapshot: locked)
        try IntentFixtures.saveRegister(
            in: store,
            on: locked.id,
            text: "secret needle",
            entryTime: base
        )
        var reloadCount = 0
        var syncCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: {}
        )

        let lockedID = locked.id
        #expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
            try CreateTextRegisterIntent.resolve(
                text: "new text",
                registerBin: lockedEntity,
                services: services
            )
        }
        let url = try #require(URL(string: "https://example.com"))
        #expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
            try CreateLinkRegisterIntent.resolve(
                url: url,
                registerBin: lockedEntity,
                services: services
            )
        }
        await #expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
            try await SearchRegistersIntent.resolve(
                query: "needle",
                registerBin: lockedEntity,
                kind: .any,
                services: services
            )
        }
        let unfiltered = try await SearchRegistersIntent.resolve(
            query: "needle",
            registerBin: nil,
            kind: .any,
            services: services
        )
        #expect(unfiltered.isEmpty)
        #expect(reloadCount == 0)
        #expect(syncCount == 0)
    }
}
