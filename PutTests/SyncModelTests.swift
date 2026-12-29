import Foundation
import Testing
@testable import Put

struct SyncModelTests {
    @Test func defaultOffAndAvailableEnableTogglesOnAndOffPersisted() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let container = store.container
        let factory = SyncTestTransportFactory()
        let checker = FakeCloudAccountChecker()
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            checker: checker
        )

        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(try !store.iCloudSyncEnabled())

        await model.setEnabled(true)
        #expect(model.isEnabled)
        #expect(model.status == .on)
        #expect(checker.checkCount == 1)
        #expect(try store.iCloudSyncEnabled())
        #expect(store.container === container)
        #expect(try store.registers().count == 3)
        #expect(factory.transports.count == 1)
        #expect(factory.transports[0].uploads.count == 1)
        let uploaded = try #require(factory.transports[0].uploads.first)
        #expect(uploaded.historyCapacity == 100)
        #expect(uploaded.registers.contains { $0.id == StorageFixtures.historyRegisterID })
        #expect(uploaded.registers.contains { $0.id == StorageFixtures.customRegisterID })
        #expect(!uploaded.registers.contains { $0.id == StorageFixtures.localOnlyRegisterID })

        await model.setEnabled(false)
        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(try !store.iCloudSyncEnabled())
        #expect(factory.transports[0].stopCount == 1)
        #expect(store.container === container)
        #expect(try store.registers().count == 3)
    }

    @Test func persistedOnRestoresAfterAvailabilityCheck() async throws {
        let store = try StorageFixtures.makeStore()
        let factory = SyncTestTransportFactory()
        let checker = FakeCloudAccountChecker()
        let (first, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            checker: checker
        )
        await first.setEnabled(true)
        #expect(try store.iCloudSyncEnabled())

        let secondFactory = SyncTestTransportFactory()
        let (second, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: secondFactory,
            checker: checker
        )
        #expect(!second.isEnabled)
        #expect(second.status == .off)
        await second.restoreIfNeeded()
        #expect(second.isEnabled)
        #expect(second.status == .on)
        #expect(secondFactory.transports.count == 1)
    }

    @Test func unavailableSignedOutAndErrorRevertOffWithoutTransport() async throws {
        let cases: [CloudAccountAvailability] = [.noAccount, .unavailable, .error]
        #expect(CloudAccountAvailability.signedOut == .noAccount)
        for availability in cases {
            let store = try StorageFixtures.makeStore()
            try StorageFixtures.seed(store)
            let container = store.container
            let before = try store.registers()
            let factory = SyncTestTransportFactory()
            let checker = FakeCloudAccountChecker(availability: availability)
            let (model, _) = SyncTestFixtures.makeModel(
                store: store,
                factory: factory,
                checker: checker
            )

            await model.setEnabled(true)
            #expect(!model.isEnabled)
            #expect(model.status == .iCloudUnavailable)
            #expect(model.status.label == "iCloud unavailable")
            #expect(checker.checkCount == 1)
            #expect(factory.transports.isEmpty)
            #expect(try !store.iCloudSyncEnabled())
            #expect(store.container === container)
            #expect(try store.registers() == before)
        }
    }

    @Test func transportSetupAndUploadFailuresRevertOffWithSetupStatus() async throws {
        let setupStore = try StorageFixtures.makeStore()
        try StorageFixtures.seed(setupStore)
        let setupFactory = SyncTestTransportFactory()
        setupFactory.failSetup = true
        let (setupModel, _) = SyncTestFixtures.makeModel(
            store: setupStore,
            factory: setupFactory
        )
        await setupModel.setEnabled(true)
        #expect(!setupModel.isEnabled)
        #expect(setupModel.status == .setupFailed)
        #expect(setupModel.status.label == "CloudKit container/setup failure")
        #expect(try !setupStore.iCloudSyncEnabled())
        #expect(try setupStore.registers().count == 3)

        let uploadStore = try StorageFixtures.makeStore()
        try StorageFixtures.seed(uploadStore)
        let uploadContainer = uploadStore.container
        let before = try uploadStore.registers()
        let uploadFactory = SyncTestTransportFactory()
        uploadFactory.configure = { $0.failUpload = true }
        let (uploadModel, _) = SyncTestFixtures.makeModel(
            store: uploadStore,
            factory: uploadFactory
        )
        await uploadModel.setEnabled(true)
        #expect(!uploadModel.isEnabled)
        #expect(uploadModel.status == .setupFailed)
        #expect(uploadFactory.transports.count == 1)
        #expect(uploadFactory.transports[0].stopCount == 1)
        #expect(try !uploadStore.iCloudSyncEnabled())
        #expect(uploadStore.container === uploadContainer)
        #expect(try uploadStore.registers() == before)
        #expect(try uploadStore.historyCapacity() == 100)
    }

    @Test func missingCloudKitEntitlementRevertsOffWithSetupFailureStatus() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        let checker = FakeCloudAccountChecker(availability: .missingEntitlement)
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            checker: checker
        )

        await model.setEnabled(true)
        #expect(!model.isEnabled)
        #expect(model.status == .setupFailed)
        #expect(factory.transports.isEmpty)
        #expect(try !store.iCloudSyncEnabled())
    }

    @Test func cloudAccountCheckerSkipsCloudKitProbeWithoutEntitlement() async {
        var checkCount = 0
        let checker = SystemCloudAccountChecker {
            checkCount += 1
            return false
        }
        #expect(await checker.checkAvailability() == .missingEntitlement)
        #expect(checkCount == 1)
    }

    @Test func statusLabelsAndPresentationExposeOnlyTruthfulAutomaticStates() {
        #expect(SyncStatus.off.label == "Off")
        #expect(SyncStatus.on.label == "On")
        #expect(SyncStatus.iCloudUnavailable.label == "iCloud unavailable")
        #expect(SyncStatus.setupFailed.label == "CloudKit container/setup failure")
        #expect(SyncStatus.off.isError == false)
        #expect(SyncStatus.on.isError == false)
        #expect(SyncStatus.iCloudUnavailable.isError)
        #expect(SyncStatus.setupFailed.isError)

        #expect(SyncSettingsPresentation.title == "Enable iCloud Sync")
        #expect(SyncSettingsPresentation.statusTitle == "Status")
        #expect(!SyncSettingsPresentation.defaultIsEnabled)
        #expect(!SyncSettingsPresentation.caption.isEmpty)
        #expect(SyncSettingsPresentation.showsAutomaticStatus)
        #expect(!SyncSettingsPresentation.showsSynchronizeNow)
        #expect(!SyncSettingsPresentation.showsLastSync)
        #expect(!SyncSettingsPresentation.showsTransferProgress)
        #expect(!SyncSettingsPresentation.showsConflictPrompt)
    }

    @Test func disableStopsTransportAndRecordsChangesForNextEnable() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        await model.setEnabled(false)

        let newID = UUID()
        try store.saveRegister(
            SyncTestFixtures.textRegister(
                id: newID,
                on: StorageFixtures.customBoardID,
                text: "while disabled",
                at: StorageFixtures.timestamp.addingTimeInterval(5)
            )
        )
        try store.deleteRegister(id: StorageFixtures.historyRegisterID)

        await model.setEnabled(true)
        #expect(factory.transports.count == 2)
        let projected = try #require(factory.transports[1].uploads.last)
        #expect(projected.registers.contains { $0.id == newID })
        #expect(!projected.registers.contains { $0.id == StorageFixtures.historyRegisterID })
        #expect(try store.register(id: newID)?.text == "while disabled")
        #expect(try store.register(id: StorageFixtures.historyRegisterID) == nil)
    }
}
