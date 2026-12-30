import Foundation
import SwiftData
import Testing
@testable import Put

struct PutStoreTests {
    @Test func newestHistoryRegisterMatchesRegisterBinOrderAndIgnoresCustomRegisterBins() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let custom = try store.createRegisterBin(
            name: "Custom",
            color: .blue,
            at: StorageFixtures.timestamp
        )
        let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
        let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
        let legacyID = UUID(uuidString: "00000000-0000-0000-0000-000000000030")!
        let customID = UUID(uuidString: "00000000-0000-0000-0000-000000000040")!
        let newestID = UUID(uuidString: "00000000-0000-0000-0000-000000000050")!

        func makeRegister(
            id: UUID,
            owner: UUID,
            entryTime: Date?
        ) -> RegisterSnapshot {
            RegisterSnapshot(
                id: id,
                registerBinID: owner,
                kind: .text,
                text: id.uuidString,
                captureTime: StorageFixtures.timestamp,
                entryTime: entryTime,
                updatedAt: StorageFixtures.timestamp
            )
        }

        #expect(try store.newestClipboardHistoryRegister() == nil)
        try store.saveRegister(makeRegister(id: legacyID, owner: RegisterBinIdentifiers.clipboardHistory, entryTime: nil))
        try store.saveRegister(
            makeRegister(
                id: secondID,
                owner: RegisterBinIdentifiers.clipboardHistory,
                entryTime: StorageFixtures.timestamp
            )
        )
        try store.saveRegister(
            makeRegister(
                id: firstID,
                owner: RegisterBinIdentifiers.clipboardHistory,
                entryTime: StorageFixtures.timestamp
            )
        )
        try store.saveRegister(
            makeRegister(
                id: customID,
                owner: custom.id,
                entryTime: StorageFixtures.timestamp.addingTimeInterval(60)
            )
        )

        #expect(try store.newestClipboardHistoryRegister()?.id == firstID)

        try store.saveRegister(
            makeRegister(
                id: newestID,
                owner: RegisterBinIdentifiers.clipboardHistory,
                entryTime: StorageFixtures.timestamp.addingTimeInterval(1)
            )
        )
        #expect(try store.newestClipboardHistoryRegister()?.id == newestID)

        try store.deleteRegister(id: newestID)
        try store.deleteRegister(id: firstID)
        try store.deleteRegister(id: secondID)
        #expect(try store.newestClipboardHistoryRegister()?.id == legacyID)
    }

    @Test func projectionSnapshotContainsOnlyEligibleRecordsAndHistoryCapacity() throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)

        let snapshot = try store.projectionSnapshot()
        #expect(
            snapshot.registerBins.map(\.id) == [
                RegisterBinIdentifiers.clipboardHistory,
                StorageFixtures.customBoardID,
            ])
        #expect(
            snapshot.registers.map(\.id)
                == [
                    StorageFixtures.historyRegisterID,
                    StorageFixtures.customRegisterID,
                ].sorted()
        )
        #expect(snapshot.historyCapacity == 100)
        #expect(snapshot.registers.allSatisfy { $0.registerBinID != nil })
    }

    @Test func payloadBearingRegisterNeverProjects() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let payloadID = UUID()
        try store.saveRegister(
            RegisterSnapshot(
                id: payloadID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "has local bytes",
                localPayload: Data([1, 2, 3]),
                isSyncEligible: true
            )
        )

        let snapshot = try store.projectionSnapshot()
        #expect(snapshot.registers.isEmpty)
    }

    @Test func remoteApplicationIsIdempotentByStableIDWithoutContentDedupe() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let firstID = UUID()
        let secondID = UUID()
        let first = ProjectedRegisterSnapshot(
            id: firstID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "identical content",
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp
        )
        let second = ProjectedRegisterSnapshot(
            id: secondID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "identical content",
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp
        )

        try store.applyRemoteRegister(first)
        try store.applyRemoteRegister(first)
        var registers = try store.registers()
        #expect(registers.count == 1)
        #expect(registers.first?.id == firstID)
        #expect(registers.first?.isSyncEligible == true)
        #expect(registers.first?.localPayload == nil)
        #expect(registers.first?.captureTime == StorageFixtures.timestamp)

        try store.applyRemoteRegister(second)
        registers = try store.registers()
        #expect(registers.count == 2)
        #expect(Set(registers.map(\.id)) == [firstID, secondID])
        #expect(registers.allSatisfy { $0.text == "identical content" })

        let updated = ProjectedRegisterSnapshot(
            id: firstID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "updated by ID",
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp.addingTimeInterval(60),
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
        )
        try store.applyRemoteRegister(updated)
        try store.applyRemoteRegister(updated)
        registers = try store.registers()
        #expect(registers.count == 2)
        #expect(try store.register(id: firstID)?.text == "updated by ID")
        #expect(try store.register(id: secondID)?.text == "identical content")
        #expect(try store.register(id: firstID)?.entryTime == updated.entryTime)
    }

    @Test func remoteUpsertPreservesLocalFields() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let eligibleID = UUID()
        let localOnlyID = UUID()
        let payload = try JSONEncoder().encode(PasteboardSnapshot.plainText("local text"))
        let metadata = Data([4, 5, 6])
        try store.saveRegister(
            RegisterSnapshot(
                id: eligibleID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "local text",
                sourceAppBundleID: "com.example.App",
                sourceAppName: "Example",
                snapshotPayload: payload,
                isSyncEligible: true,
                captureTime: StorageFixtures.timestamp,
                entryTime: StorageFixtures.timestamp,
                updatedAt: StorageFixtures.timestamp
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: localOnlyID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "local-only text",
                sourceAppBundleID: "com.example.Local",
                sourceAppName: "Local",
                snapshotPayload: payload,
                localPayload: payload,
                localMetadataPayload: metadata,
                isSyncEligible: true,
                captureTime: StorageFixtures.timestamp,
                entryTime: StorageFixtures.timestamp,
                updatedAt: StorageFixtures.timestamp
            )
        )

        let remoteSnapshot = PasteboardSnapshot.plainText("remote text")
        let remote = ProjectedRegisterSnapshot(
            id: eligibleID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "remote text",
            payloadData: try JSONEncoder().encode(remoteSnapshot),
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
        )
        try store.applyRemoteRegister(remote)

        let stored = try #require(try store.register(id: eligibleID))
        #expect(stored.text == "remote text")
        #expect(stored.sourceAppBundleID == "com.example.App")
        #expect(stored.sourceAppName == "Example")
        #expect(stored.capturedSnapshot == remoteSnapshot)
        #expect(stored.localPayload == nil)
        #expect(stored.isSyncEligible == true)
        let plan = try #require(await CommitPlanner.plan(for: stored))
        #expect(plan.pasteboardSnapshot == remoteSnapshot)

        let collision = ProjectedRegisterSnapshot(
            id: localOnlyID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "remote collision",
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
        )
        try store.applyRemoteRegister(collision)
        let unchanged = try #require(try store.register(id: localOnlyID))
        #expect(unchanged.text == "local-only text")
        #expect(unchanged.sourceAppBundleID == "com.example.Local")
        #expect(unchanged.sourceAppName == "Local")
        #expect(unchanged.snapshotPayload == payload)
        #expect(unchanged.localPayload == payload)
        #expect(unchanged.localMetadataPayload == metadata)
    }

    @Test func linkPayloadProjectsAndSurvivesRemoteUpsert() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let id = UUID()
        let localSnapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.url,
                            data: Data("https://example.com/one".utf8)
                        ),
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("https://example.com/one".utf8)
                        ),
                    ]
                )
            ]
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: id,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .link,
                text: "https://example.com/one",
                sourceAppBundleID: "com.example.Browser",
                sourceAppName: "Browser",
                snapshotPayload: try JSONEncoder().encode(localSnapshot),
                isSyncEligible: true,
                captureTime: StorageFixtures.timestamp,
                entryTime: StorageFixtures.timestamp,
                updatedAt: StorageFixtures.timestamp
            )
        )

        let projected = try #require(store.projectionSnapshot().registers.first)
        #expect(projected.payloadData != nil)
        #expect(
            projected.payloadData.flatMap {
                try? JSONDecoder().decode(PasteboardSnapshot.self, from: $0)
            } == localSnapshot)

        let remoteSnapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.url,
                            data: Data("https://example.com/two".utf8)
                        ),
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("https://example.com/two".utf8)
                        ),
                    ]
                )
            ]
        )
        let remote = ProjectedRegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .link,
            text: "https://example.com/two",
            payloadData: try JSONEncoder().encode(remoteSnapshot),
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
        )
        try store.applyRemoteRegister(remote)

        let fetched = try store.register(id: id)
        let stored = try #require(fetched)
        #expect(stored.kind == .link)
        #expect(stored.sourceAppBundleID == "com.example.Browser")
        #expect(stored.capturedSnapshot == remoteSnapshot)
        let plan = try #require(await CommitPlanner.plan(for: stored))
        #expect(plan.pasteboardSnapshot == remoteSnapshot)
    }

    @Test func richTextPayloadProjectsAndSurvivesRemoteUpsert() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let id = UUID()
        let localSnapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(representations: [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.rtf,
                        data: Data("{\\rtf1\\ansi Local}".utf8)
                    ),
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.html,
                        data: Data("<b>Local</b>".utf8)
                    ),
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.utf8PlainText,
                        data: Data("Local".utf8)
                    ),
                ])
            ]
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: id,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .richText,
                text: "Local",
                snapshotPayload: try JSONEncoder().encode(localSnapshot),
                isSyncEligible: true,
                captureTime: StorageFixtures.timestamp,
                entryTime: StorageFixtures.timestamp,
                updatedAt: StorageFixtures.timestamp
            )
        )

        let projected = try #require(store.projectionSnapshot().registers.first)
        let projectedPayload = try #require(projected.payloadData)
        #expect(
            try JSONDecoder().decode(PasteboardSnapshot.self, from: projectedPayload)
                == localSnapshot)

        let remoteSnapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(representations: [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.rtf,
                        data: Data("{\\rtf1\\ansi Remote}".utf8)
                    ),
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.html,
                        data: Data("<b>Remote</b>".utf8)
                    ),
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.utf8PlainText,
                        data: Data("Remote".utf8)
                    ),
                ])
            ]
        )
        let remote = ProjectedRegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .richText,
            text: "Remote",
            payloadData: try JSONEncoder().encode(remoteSnapshot),
            captureTime: StorageFixtures.timestamp,
            entryTime: StorageFixtures.timestamp,
            updatedAt: StorageFixtures.timestamp.addingTimeInterval(60)
        )
        try store.applyRemoteRegister(remote)

        let stored = try #require(try store.register(id: id))
        #expect(stored.capturedSnapshot == remoteSnapshot)
        let plan = try #require(await CommitPlanner.plan(for: stored))
        #expect(plan.pasteboardSnapshot == remoteSnapshot)
    }

    @Test func remoteBoardsAndHistoryCapacityApplyIdempotently() throws {
        let store = try StorageFixtures.makeStore()
        let board = RegisterBinSnapshot(
            id: StorageFixtures.customBoardID,
            name: "Remote Board",
            colorName: RegisterBinPalette.orange.rawValue,
            orderIndex: 2,
            updatedAt: StorageFixtures.timestamp
        )
        try store.applyRemoteRegisterBin(board)
        try store.applyRemoteRegisterBin(board)
        #expect(try store.registerBins().count == 1)
        #expect(try store.registerBin(id: board.id) == board)

        try store.applyRemoteHistoryCapacity(10_000, updatedAt: StorageFixtures.timestamp)
        try store.applyRemoteHistoryCapacity(10_000, updatedAt: StorageFixtures.timestamp)
        #expect(try store.historyCapacity() == 10_000)
        let settingCount = try ModelContext(store.container)
            .fetch(FetchDescriptor<AppSetting>())
            .filter { $0.key == HistoryCapacity.settingKey }
            .count
        #expect(settingCount == 1)
    }
}
