import Foundation
import Testing

@testable import Put

extension SyncRefreshConcurrencyTests {
	@Test
	func mutationDuringFallbackConversionRebuildsAndUploadsLatestSource()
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
		let baselineBeforeRefresh = try canonical.projectionBaseline()
		applyRemoteRegisterChange(to: transport)
		let sourceReads = store.canonicalSourceReads
		let conversions = await converter.conversionCount()
		let uploads = transport.uploads.count
		let gate = RefreshGate()
		await converter.gateConversion(conversions + 2, gate)

		let refreshing = Task { try await controller.refreshFromStore() }
		await gate.waitUntilHeld()
		let newID = UUID()
		let mutationTime = StorageFixtures.timestamp.addingTimeInterval(120)
		try canonical.saveRegister(
			SyncTestFixtures.textRegister(
				id: newID,
				text: "mutation during fallback conversion",
				at: mutationTime
			)
		)
		await gate.release()
		let outcome = try await refreshing.value

		#expect(outcome == .completed)
		#expect(store.canonicalSourceReads == sourceReads + 3)
		#expect(await converter.conversionCount() == conversions + 3)
		#expect(transport.uploads.count == uploads + 1)
		let uploaded = try #require(transport.uploads.last)
		#expect(uploaded.registers.contains { $0.id == newID })
		#expect(
			uploaded.registers.first {
				$0.id == StorageFixtures.customRegisterID
			}?.text == "remote newer"
		)
		#expect(uploaded == (try canonical.projectionSnapshot()))
		let baseline = try #require(try canonical.projectionBaseline())
		#expect(baseline != baselineBeforeRefresh)
		#expect(baseline == ProjectionSyncBaseline(snapshot: uploaded))
	}

	@Test
	func cancellingDuringFallbackConversionDoesNotUploadOrUpdateBaseline()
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
		let baseline = try canonical.projectionBaseline()
		applyRemoteRegisterChange(to: transport)
		let uploads = transport.uploads.count
		let conversions = await converter.conversionCount()
		let gate = RefreshGate()
		await converter.gateConversion(conversions + 2, gate)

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

	private func applyRemoteRegisterChange(to transport: SyncTestTransport) {
		let later = StorageFixtures.timestamp.addingTimeInterval(20)
		var remote = transport.remoteSnapshot
		remote.registers = remote.registers.map { register in
			guard register.id == StorageFixtures.customRegisterID else {
				return register
			}
			var updated = register
			updated.text = "remote newer"
			updated.updatedAt = later
			return updated
		}
		transport.remoteSnapshot = remote
	}
}
