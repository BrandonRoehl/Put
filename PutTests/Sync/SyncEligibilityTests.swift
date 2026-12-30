import Foundation
import Testing
@testable import Put

struct SyncEligibilityTests {
    @Test func registerBinsAndEligibleRegisterKindsProjectWithOwnershipAndTimestamps() throws {
        let store = try StorageFixtures.makeStore()
        let base = StorageFixtures.timestamp
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Work", color: .blue, at: base)
        try store.recolorRegisterBin(id: custom.id, color: .purple, at: base.addingTimeInterval(1))

        let text = SyncTestFixtures.textRegister(text: "text", at: base)
        let rich = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .richText,
            text: "rich",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base.addingTimeInterval(1),
            updatedAt: base.addingTimeInterval(1)
        )
        let link = RegisterSnapshot(
            id: UUID(),
            registerBinID: custom.id,
            kind: .link,
            text: "https://example.com",
            isSyncEligible: true,
            captureTime: base.addingTimeInterval(2),
            entryTime: base.addingTimeInterval(2),
            updatedAt: base.addingTimeInterval(2)
        )
        try store.saveRegister(text)
        try store.saveRegister(rich)
        try store.saveRegister(link)
        try store.setHistoryCapacity(10_000)

        let snapshot = try store.projectionSnapshot()
        #expect(snapshot.registerBins.map(\.id) == [RegisterBinIdentifiers.clipboardHistory, custom.id])
        let projectedBoard = try #require(snapshot.registerBins.first { $0.id == custom.id })
        #expect(projectedBoard.name == "Work")
        #expect(projectedBoard.colorName == RegisterBinPalette.purple.rawValue)
        #expect(projectedBoard.orderIndex == 1)
        #expect(projectedBoard.updatedAt == base.addingTimeInterval(1))
        #expect(Set(snapshot.registers.map(\.id)) == [text.id, rich.id, link.id])
        #expect(snapshot.registers.first { $0.id == link.id }?.registerBinID == custom.id)
        #expect(
            snapshot.registers.first { $0.id == rich.id }?.entryTime == base.addingTimeInterval(1))
        #expect(
            snapshot.registers.first { $0.id == link.id }?.captureTime == base.addingTimeInterval(2)
        )
        #expect(snapshot.historyCapacity == 10_000)
    }

    @Test func localOnlyVariantsAndNonCapacitySettingsNeverEnterProjection() throws {
        let store = try StorageFixtures.makeStore()
        let base = StorageFixtures.timestamp
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let custom = try store.createRegisterBin(name: "Local", color: .red, at: base)
        let localOnlyRegisters: [RegisterSnapshot] = [
            RegisterSnapshot(
                id: UUID(),
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .image,
                localPayload: Data([1]),
                isSyncEligible: true,
                captureTime: base,
                entryTime: base
            ),
            RegisterSnapshot(
                id: UUID(),
                registerBinID: custom.id,
                kind: .files,
                localMetadataPayload: Data([2]),
                isSyncEligible: true,
                captureTime: base,
                entryTime: base
            ),
            RegisterSnapshot(
                id: UUID(),
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .richText,
                text: "embedded attachment",
                localPayload: Data([3]),
                isSyncEligible: true,
                captureTime: base,
                entryTime: base
            ),
            RegisterSnapshot(
                id: UUID(),
                registerBinID: custom.id,
                kind: .link,
                text: "https://local.example",
                isSyncEligible: false,
                captureTime: base,
                entryTime: base
            ),
        ]
        for register in localOnlyRegisters {
            try store.saveRegister(register)
        }
        let eligible = SyncTestFixtures.textRegister(text: "eligible", at: base)
        try store.saveRegister(eligible)
        try store.setHistoryCapacity(100_000)
        let baseline = try store.projectionSnapshot()
        #expect(Set(baseline.registers.map(\.id)) == [eligible.id])
        #expect(!baseline.registers.contains { localOnlyRegisters.map(\.id).contains($0.id) })

        try store.setLaunchAtLogin(false)
        try store.setAlwaysPastePlainText(true)
        try store.setSoundEffectsEnabled(true)
        try store.setShowMenuBarIcon(false)
        try store.setDirectPasteEnabled(false)
        try store.setFileStorageMode(.storeCopies)
        try store.setLastViewedRegisterBinID(custom.id)
        try store.setRulesSettings(
            RulesSettings(
                ignoreConfidentialData: false,
                ignoreAutoGeneratedContent: true,
                excludedApps: []
            )
        )
        try store.setQuickPasteModifier(.option)
        try store.setPlainTextModifier(.control)
        try store.setICloudSyncEnabled(true)
        #expect(try store.projectionSnapshot() == baseline)
        #expect(try store.projectionSnapshot().historyCapacity == 100_000)
    }

    @Test func stableIDUpsertsAreIdempotentAndRemoteImportsSkipContentDedupe() async throws {
        let harness = try CaptureHarness()
        let store = harness.store
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        harness.monitor.onOutcome = { outcome in
            switch outcome {
            case .captured, .coalesced:
                model.requestRefresh()
            default:
                break
            }
        }
        let base = CaptureTestSupport.baseTime
        let first = await harness.copy("A", at: base)
        let firstRegisterID = try #require(store.clipboardHistoryRegisters().first?.id)
        #expect(try #require(first).isCaptured)
        await model.waitForRefresh()
        #expect(Set(factory.transports[0].remoteSnapshot.registers.map(\.id)).count == 1)

        let second = await harness.copy("A", at: base.addingTimeInterval(5))
        #expect(second == .coalesced(firstRegisterID))
        await model.waitForRefresh()
        #expect(try store.clipboardHistoryRegisters().count == 1)
        #expect(factory.transports[0].remoteSnapshot.registers.count == 1)
        #expect(
            factory.transports[0].remoteSnapshot.registers.first?.updatedAt
                == base.addingTimeInterval(5)
        )

        let remoteFirstID = UUID()
        let remoteSecondID = UUID()
        let remoteFirst = ProjectedRegisterSnapshot(
            id: remoteFirstID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "same remote content",
            captureTime: base.addingTimeInterval(10),
            entryTime: base.addingTimeInterval(10),
            updatedAt: base.addingTimeInterval(10)
        )
        let remoteSecond = ProjectedRegisterSnapshot(
            id: remoteSecondID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "same remote content",
            captureTime: base.addingTimeInterval(10),
            entryTime: base.addingTimeInterval(10),
            updatedAt: base.addingTimeInterval(10)
        )
        try store.applyRemoteRegister(remoteFirst)
        try store.applyRemoteRegister(remoteFirst)
        try store.applyRemoteRegister(remoteSecond)
        model.requestRefresh()
        await model.waitForRefresh()
        #expect(try store.registers().map(\.id).filter { $0 == remoteFirstID }.count == 1)
        #expect(try store.register(id: remoteFirstID)?.text == "same remote content")
        #expect(try store.register(id: remoteSecondID)?.text == "same remote content")
        #expect(try store.register(id: remoteFirstID)?.sourceAppBundleID == nil)
        #expect(try store.register(id: remoteFirstID)?.snapshotPayload == nil)
        #expect(factory.transports[0].remoteSnapshot.registers.count == 3)

        let projected = try store.projectionSnapshot()
        let transport = SyncTestTransport(
            remoteSnapshot: ProjectionSnapshot(registerBins: [], registers: [])
        )
        try transport.upload(projected)
        try transport.upload(projected)
        #expect(try transport.currentSnapshot() == projected)
    }
}
