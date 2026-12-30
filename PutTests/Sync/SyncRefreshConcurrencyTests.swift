import Foundation
import Testing

@testable import Put

struct SyncRefreshConcurrencyTests {
    @Test func refreshRequestIsAsynchronousAndDoesNotReconcileSynchronously() async throws {
        let store = InstrumentedPutStore(base: try StorageFixtures.makeStore())
        try StorageFixtures.seed(store)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            converter: converter
        )
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let sourceReads = store.canonicalSourceReads
        let remoteReads = transport.snapshotReads
        let uploads = transport.uploads.count
        let gate = RefreshGate()
        await converter.gateNextConversion(gate)

        model.requestRefresh()
        #expect(store.canonicalSourceReads == sourceReads)
        #expect(transport.snapshotReads == remoteReads)
        #expect(transport.uploads.count == uploads)

        let wait = Task { await model.waitForRefresh() }
        await gate.waitUntilHeld()
        #expect(store.canonicalSourceReads == sourceReads + 1)
        #expect(transport.snapshotReads == remoteReads + 1)
        await gate.release()
        await wait.value
        #expect(transport.uploads.count == uploads + 1)
    }

    @Test func mutationDuringEnableQueuesTrailingRefreshWithoutLostData() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            converter: converter
        )
        let gate = RefreshGate()
        await converter.gateNextConversion(gate)

        let enabling = Task { await model.setEnabled(true) }
        await gate.waitUntilHeld()
        let newID = UUID()
        try store.saveRegister(
            SyncTestFixtures.textRegister(
                id: newID,
                text: "captured during enable",
                at: StorageFixtures.timestamp.addingTimeInterval(100)
            )
        )
        model.requestRefresh()
        await gate.release()
        await enabling.value

        let transport = try #require(factory.transports.first)
        #expect(transport.uploads.count == 2)
        #expect(transport.uploads.last?.registers.contains { $0.id == newID } == true)
        #expect(model.isEnabled)
        #expect(model.status == .on)
        #expect(!model.isBusy)
    }

    @Test func burstCoalescesIntoActivePlusOneTrailingPassWithoutLostMutations() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        var remoteChanges = 0
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            converter: converter,
            onRemoteChange: { remoteChanges += 1 }
        )
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let remoteReads = transport.snapshotReads
        let uploads = transport.uploads.count
        let conversions = await converter.conversionCount()
        let changes = remoteChanges
        let gate = RefreshGate()
        await converter.gateNextConversion(gate)

        let refresh = Task { await model.refresh() }
        await gate.waitUntilHeld()
        var newIDs: [UUID] = []
        let base = StorageFixtures.timestamp.addingTimeInterval(100)
        for index in 0..<5 {
            let id = UUID()
            newIDs.append(id)
            try store.saveRegister(
                SyncTestFixtures.textRegister(
                    id: id,
                    text: "burst \(index)",
                    at: base.addingTimeInterval(Double(index))
                )
            )
            model.requestRefresh()
        }
        await gate.release()
        await refresh.value

        #expect(transport.snapshotReads - remoteReads == 2)
        #expect(transport.uploads.count - uploads == 1)
        #expect(await converter.conversionCount() - conversions == 3)
        let uploaded = try #require(transport.uploads.last)
        #expect(
            newIDs.allSatisfy { id in
                uploaded.registers.contains { $0.id == id }
            })
        #expect(model.status == .on)
        #expect(remoteChanges - changes == 1)
    }

    @Test func mutationDuringPlanningIsNotLostOrOverwrittenByStaleRemotePlan() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            converter: converter
        )
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let base = StorageFixtures.timestamp
        let later = base.addingTimeInterval(20)
        var remote = transport.remoteSnapshot
        remote.registers = remote.registers.map { register in
            guard register.id == StorageFixtures.customRegisterID else { return register }
            var updated = register
            updated.text = "remote newer"
            updated.updatedAt = later
            return updated
        }
        transport.remoteSnapshot = remote
        let gate = RefreshGate()
        await converter.gateNextConversion(gate)

        let refresh = Task { await model.refresh() }
        await gate.waitUntilHeld()
        var local = try #require(try store.register(id: StorageFixtures.customRegisterID))
        local.text = "local mutation after snapshot"
        local.updatedAt = base.addingTimeInterval(30)
        local.entryTime = base.addingTimeInterval(30)
        try store.saveRegister(local)
        model.requestRefresh()
        await gate.release()
        await refresh.value

        #expect(
            try store.register(id: StorageFixtures.customRegisterID)?.text
                == "local mutation after snapshot")
        let uploaded = try #require(transport.uploads.last)
        #expect(
            uploaded.registers.first { $0.id == StorageFixtures.customRegisterID }?.text
                == "local mutation after snapshot")
        #expect(model.status == .on)
    }

    @Test func disablingDuringActiveRefreshStopsTransportAndIgnoresLateWork() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        var remoteChanges = 0
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            converter: converter,
            onRemoteChange: { remoteChanges += 1 }
        )
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let uploads = transport.uploads.count
        let changes = remoteChanges
        let gate = RefreshGate()
        await converter.gateNextConversion(gate)

        let refresh = Task { await model.refresh() }
        await gate.waitUntilHeld()
        await model.setEnabled(false)
        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(!model.isBusy)
        #expect(try !store.iCloudSyncEnabled())
        #expect(transport.stopCount == 1)
        await gate.release()
        await refresh.value

        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(transport.uploads.count == uploads)
        #expect(transport.stopCount == 1)
        #expect(remoteChanges == changes)
    }

    @Test func refreshErrorsAreTruthfulAndLaterRefreshRecovers() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        var remoteChanges = 0
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            onRemoteChange: { remoteChanges += 1 }
        )
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let uploads = transport.uploads.count
        transport.failUpload = true

        await model.refresh()
        #expect(model.isEnabled)
        #expect(model.status == .setupFailed)
        #expect(transport.uploads.count == uploads)
        #expect(remoteChanges == 1)

        transport.failUpload = false
        let newID = UUID()
        try store.saveRegister(
            SyncTestFixtures.textRegister(
                id: newID,
                text: "recovered",
                at: StorageFixtures.timestamp.addingTimeInterval(50)
            )
        )
        await model.refresh()
        #expect(model.status == .on)
        #expect(remoteChanges == 2)
        #expect(
            transport.uploads.last?.registers.contains { $0.id == newID } == true)
    }

    @Test func refreshStoreReadFailureSurfacesSetupStatusWithoutUpload() async throws {
        let canonical = try StorageFixtures.makeStore()
        try StorageFixtures.seed(canonical)
        let store = InstrumentedPutStore(base: canonical)
        let factory = SyncTestTransportFactory()
        let (model, _) = SyncTestFixtures.makeModel(store: store, factory: factory)
        await model.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let uploads = transport.uploads.count
        store.injectedCanonicalSourceError = SyncTestError.setupFailed

        await model.refresh()
        #expect(model.isEnabled)
        #expect(model.status == .setupFailed)
        #expect(transport.uploads.count == uploads)
    }

    @Test func restoreCoalescesConcurrentCallsAndOrdersFollowingRefreshAfterEnable() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        try store.setICloudSyncEnabled(true)
        let factory = SyncTestTransportFactory()
        let checker = FakeCloudAccountChecker()
        let gate = RefreshGate()
        checker.checkGate = gate
        var remoteChanges = 0
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            checker: checker,
            onRemoteChange: { remoteChanges += 1 }
        )

        let firstRestore = Task { await model.restoreIfNeeded() }
        await gate.waitUntilHeld()
        #expect(!model.isEnabled)
        #expect(model.isBusy)
        #expect(factory.transports.isEmpty)
        #expect(remoteChanges == 0)

        let secondRestoreAndRefresh = Task {
            await model.restoreIfNeeded()
            await model.refresh()
        }
        await gate.release()
        await firstRestore.value
        await secondRestoreAndRefresh.value

        #expect(checker.checkCount == 1)
        #expect(model.isEnabled)
        #expect(model.status == .on)
        #expect(factory.transports.count == 1)
        #expect(factory.transports[0].uploads.count == 2)
        #expect(remoteChanges == 2)
    }

    @Test func disablingDuringAvailabilityCheckCancelsLateEnable() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let factory = SyncTestTransportFactory()
        let checker = FakeCloudAccountChecker()
        let gate = RefreshGate()
        checker.checkGate = gate
        let (model, _) = SyncTestFixtures.makeModel(
            store: store,
            factory: factory,
            checker: checker
        )

        let enabling = Task { await model.setEnabled(true) }
        await gate.waitUntilHeld()
        #expect(model.isBusy)
        #expect(!model.isEnabled)
        #expect(factory.transports.isEmpty)
        await model.setEnabled(false)
        #expect(!model.isBusy)
        #expect(model.status == .off)
        await gate.release()
        await enabling.value

        #expect(!model.isEnabled)
        #expect(model.status == .off)
        #expect(factory.transports.isEmpty)
        #expect(try !store.iCloudSyncEnabled())
    }

    @Test func productionConversionSanitizesSyncSafePayloadOffMainActor() async throws {
        let base = StorageFixtures.timestamp
        let snapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("synced".utf8)
                )
            ]),
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.png,
                    data: Data([1, 2, 3])
                )
            ]),
        ])
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "synced",
            snapshotPayload: try JSONEncoder().encode(snapshot),
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let source = CanonicalProjectionSource(
            registerBins: [.clipboardHistory(updatedAt: base)],
            registers: [register],
            historyCapacity: 100,
            historyCapacityUpdatedAt: base
        )
        let probe = ExecutorProbe()
        let converter = ProjectionConverter(
            conversionObserver: { probe.record(isMainThread: Thread.isMainThread) }
        )

        let projected = try await converter.convert(source)

        #expect(probe.recorded == [false])
        let projectedRegister = try #require(projected.registers.first)
        let payload = try #require(projectedRegister.payloadData)
        let decoded = try JSONDecoder().decode(PasteboardSnapshot.self, from: payload)
        #expect(decoded.items.count == 1)
        #expect(!decoded.containsType(PasteboardTypeName.png))
        #expect(decoded.containsType(PasteboardTypeName.utf8PlainText))
    }

    @Test func controllerRefreshUsesInjectedStoreAndConverterForSinglePass() async throws {
        let canonical = try StorageFixtures.makeStore()
        try StorageFixtures.seed(canonical)
        let store = InstrumentedPutStore(base: canonical)
        let converter = GatedProjectionConverter()
        let factory = SyncTestTransportFactory()
        let controller = SyncProjectionController(
            store: store,
            makeTransport: { try factory.make() },
            converter: converter
        )
        try await controller.setEnabled(true)
        let transport = try #require(factory.transports.first)
        let reads = store.canonicalSourceReads
        let calls = await converter.conversionCount()
        let uploads = transport.uploads.count

        try canonical.saveRegister(
            SyncTestFixtures.textRegister(
                text: "new local",
                at: StorageFixtures.timestamp.addingTimeInterval(60)
            )
        )
        let outcome = try await controller.refreshFromStore()

        #expect(outcome == .completed)
        #expect(store.canonicalSourceReads == reads + 2)
        #expect(await converter.conversionCount() == calls + 2)
        #expect(transport.uploads.count == uploads + 1)
        #expect(transport.uploads.last?.registers.contains { $0.text == "new local" } == true)
    }
}
