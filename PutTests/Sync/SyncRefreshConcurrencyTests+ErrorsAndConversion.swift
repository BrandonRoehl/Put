import Foundation
import Testing

@testable import Put

extension SyncRefreshConcurrencyTests {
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
			transport.uploads.last?.registers.contains { $0.id == newID }
				== true
		)
	}

	@Test func refreshStoreReadFailureSurfacesSetupStatusWithoutUpload()
		async throws
	{
		let canonical = try StorageFixtures.makeStore()
		try StorageFixtures.seed(canonical)
		let store = InstrumentedPutStore(base: canonical)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		let transport = try #require(factory.transports.first)
		let uploads = transport.uploads.count
		store.injectedCanonicalSourceError = SyncTestError.setupFailed

		await model.refresh()
		#expect(model.isEnabled)
		#expect(model.status == .setupFailed)
		#expect(transport.uploads.count == uploads)
	}

	@Test func productionConversionSanitizesSyncSafePayloadOffMainActor()
		async throws
	{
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
			conversionObserver: {
				probe.record(isMainThread: Thread.isMainThread)
			}
		)

		let projected = try await converter.convert(source)

		#expect(probe.recorded == [false])
		let projectedRegister = try #require(projected.registers.first)
		let payload = try #require(projectedRegister.payloadData)
		let decoded = try JSONDecoder().decode(
			PasteboardSnapshot.self,
			from: payload
		)
		#expect(decoded.items.count == 1)
		#expect(!decoded.containsType(PasteboardTypeName.png))
		#expect(decoded.containsType(PasteboardTypeName.utf8PlainText))
	}

	@Test func controllerRefreshUsesInjectedStoreAndConverterForSinglePass()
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
		#expect(store.canonicalSourceReads == reads + 1)
		#expect(await converter.conversionCount() == calls + 1)
		#expect(transport.uploads.count == uploads + 1)
		#expect(
			transport.uploads.last?.registers.contains {
				$0.text == "new local"
			} == true
		)
	}
}
