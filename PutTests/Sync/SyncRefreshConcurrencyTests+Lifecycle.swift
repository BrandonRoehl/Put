import Foundation
import Testing

@testable import Put

extension SyncRefreshConcurrencyTests {
	@Test func disablingDuringActiveRefreshStopsTransportAndIgnoresLateWork()
		async throws
	{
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

	@Test
	func restoreCoalescesConcurrentCallsAndOrdersFollowingRefreshAfterEnable()
		async throws
	{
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

	@Test func disablingDuringAvailabilityCheckCancelsLateEnable() async throws
	{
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
}
