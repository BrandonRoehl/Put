import Foundation
import Testing

@testable import Put

extension SyncRefreshConcurrencyTests {
	@Test func unchangedRefreshReusesFirstConversionAndUploadsSnapshot()
		async throws
	{
		let canonical = try StorageFixtures.makeStore()
		try StorageFixtures.seed(canonical)
		let store = InstrumentedPutStore(base: canonical)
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
		let conversions = await converter.conversionCount()
		let uploads = transport.uploads.count

		await model.refresh()

		#expect(store.canonicalSourceReads == sourceReads + 1)
		#expect(await converter.conversionCount() == conversions + 1)
		#expect(transport.uploads.count == uploads + 1)
		#expect(transport.uploads.last == (try store.projectionSnapshot()))
		#expect(
			try canonical.projectionBaseline()
				== ProjectionSyncBaseline(
					snapshot: try store.projectionSnapshot()
				)
		)
	}

	@Test func localMutationDuringSuspendedConversionRebuildsBeforeUpload()
		async throws
	{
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
		let sourceReads = store.canonicalSourceReads
		let conversions = await converter.conversionCount()
		let uploads = transport.uploads.count
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)

		let refreshing = Task { try await controller.refreshFromStore() }
		await gate.waitUntilHeld()
		let newID = UUID()
		try canonical.saveRegister(
			SyncTestFixtures.textRegister(
				id: newID,
				text: "mutation during conversion",
				at: StorageFixtures.timestamp.addingTimeInterval(120)
			)
		)
		await gate.release()
		let outcome = try await refreshing.value

		#expect(outcome == .completed)
		#expect(store.canonicalSourceReads == sourceReads + 2)
		#expect(await converter.conversionCount() == conversions + 2)
		#expect(transport.uploads.count == uploads + 1)
		#expect(
			transport.uploads.last?.registers.contains { $0.id == newID }
				== true
		)
		#expect(transport.uploads.last == (try canonical.projectionSnapshot()))
	}

	@Test func cancellingRefreshDuringConversionDoesNotUploadOrUpdateBaseline()
		async throws
	{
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
		let uploads = transport.uploads.count
		let baseline = try canonical.projectionBaseline()
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)

		let refreshing = Task { try await controller.refreshFromStore() }
		await gate.waitUntilHeld()
		refreshing.cancel()
		await gate.release()
		await #expect(throws: CancellationError.self) {
			try await refreshing.value
		}

		#expect(transport.uploads.count == uploads)
		#expect(try canonical.projectionBaseline() == baseline)
		#expect(controller.isEnabled)
	}
}

extension SyncRefreshConcurrencyTests {
	@Test func localMoveDuringPlanningSurvivesRemoteDeletion() async throws {
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let converter = GatedProjectionConverter()
		let factory = SyncTestTransportFactory()
		let controller = SyncProjectionController(
			store: store,
			makeTransport: { try factory.make() },
			converter: converter
		)
		try await controller.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let id = StorageFixtures.historyRegisterID
		transport.remoteSnapshot.registers.removeAll { $0.id == id }
		let gate = RefreshGate()
		await converter.gateNextConversion(gate)
		let refresh = Task { try await controller.refreshFromStore() }
		await gate.waitUntilHeld()
		let move = Result {
			try store.moveRegister(
				id: id,
				toRegisterBin: StorageFixtures.customBoardID,
				at: StorageFixtures.timestamp.addingTimeInterval(120)
			)
		}
		await gate.release()
		let outcome = try await refresh.value
		_ = try move.get()
		#expect(outcome == .completed)
		#expect(
			try store.register(id: id)?.registerBinID
				== StorageFixtures.customBoardID
		)
		#expect(
			transport.uploads.last?.registers.first { $0.id == id }?
				.registerBinID == StorageFixtures.customBoardID
		)
	}
}
