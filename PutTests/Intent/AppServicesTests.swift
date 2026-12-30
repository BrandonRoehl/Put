import Foundation
import Testing

@testable import Put

struct AppServicesTests {
    @Test func prepareCreatesClipboardHistoryOnceAndSharesOneStore() throws {
        let store = try StorageFixtures.makeStore()
        let services = PutAppServices(store: store, now: { IntentFixtures.baseTime })
        #expect(!services.isPrepared)
        #expect(try services.store.registerBin(id: RegisterBinIdentifiers.clipboardHistory) == nil)

        let prepared = try services.prepare()
        #expect(prepared === store)
        #expect(services.isPrepared)
        let board = try #require(
            try store.registerBin(id: RegisterBinIdentifiers.clipboardHistory)
        )
        #expect(board.updatedAt == IntentFixtures.baseTime)
        #expect(services.intentService.store === store)
        let preparedService = try services.preparedIntentService()
        #expect(preparedService === services.intentService)

        try services.prepare()
        #expect(try store.registerBins().map(\.id) == [RegisterBinIdentifiers.clipboardHistory])
    }

    @Test func refreshHooksRunOnceForSharedMutationPath() throws {
        let store = try StorageFixtures.makeStore()
        let services = PutAppServices(store: store)
        var reloadCount = 0
        var syncCount = 0
        var presentCount = 0
        services.configureRefreshHooks(
            reloadOverlay: { reloadCount += 1 },
            refreshSync: { syncCount += 1 },
            presentOverlay: { presentCount += 1 }
        )

        services.notifyStoreMutated()
        #expect(reloadCount == 1)
        #expect(syncCount == 1)
        #expect(presentCount == 0)

        services.refreshOverlay()
        #expect(reloadCount == 2)
        #expect(syncCount == 1)
        services.refreshSyncProjection()
        #expect(syncCount == 2)

        services.intentService.notifyStoreMutated()
        #expect(reloadCount == 3)
        #expect(syncCount == 3)
        #expect(presentCount == 0)
    }

    @Test func openPutQueuesUntilPresentationPathInstalled() throws {
        let store = try StorageFixtures.makeStore()
        let services = PutAppServices(store: store)
        var presented = 0
        services.openPut()
        #expect(services.hasPendingOpenPut)
        #expect(presented == 0)

        services.configureRefreshHooks(
            reloadOverlay: {},
            refreshSync: {},
            presentOverlay: { presented += 1 }
        )
        #expect(!services.hasPendingOpenPut)
        #expect(presented == 1)

        services.openPut()
        #expect(presented == 2)
        #expect(try services.store.registerBin(id: RegisterBinIdentifiers.clipboardHistory) == nil)
    }

    @Test func backgroundLaunchPreparesBeforeOpenAndLatestIntentWork() async throws {
        let openStore = try StorageFixtures.makeStore()
        let openServices = PutAppServices(store: openStore)
        var presentCount = 0
        openServices.configureRefreshHooks(
            reloadOverlay: {},
            refreshSync: {},
            presentOverlay: { presentCount += 1 }
        )
        try OpenPutIntent.run(services: openServices)
        #expect(openServices.isPrepared)
        #expect(try openStore.registerBin(id: RegisterBinIdentifiers.clipboardHistory) != nil)
        #expect(presentCount == 1)

        let latestStore = try StorageFixtures.makeStore()
        let latestServices = PutAppServices(store: latestStore)
        let noResult = try await GetLatestRegisterIntent.resolve(
            kind: .any,
            registerBin: nil,
            services: latestServices
        )
        #expect(noResult == nil)
        #expect(latestServices.isPrepared)
        #expect(try latestStore.registerBin(id: RegisterBinIdentifiers.clipboardHistory) != nil)

        let registerID = UUID()
        try IntentFixtures.saveRegister(
            in: latestStore,
            id: registerID,
            on: RegisterBinIdentifiers.clipboardHistory,
            text: "background latest",
            entryTime: IntentFixtures.baseTime
        )
        let entity = try #require(
            try await GetLatestRegisterIntent.resolve(
                kind: .any,
                registerBin: nil,
                services: latestServices
            )
        )
        #expect(entity.id == registerID)
        #expect(entity.summary == "background latest")
    }
}
