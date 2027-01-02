import Foundation
import Testing

@testable import Put

struct SyncRefreshConcurrencyTests {
	@Test func refreshRequestIsAsynchronousAndDoesNotReconcileSynchronously()
		async throws
	{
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
}
