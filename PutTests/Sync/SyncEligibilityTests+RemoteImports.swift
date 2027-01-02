import Foundation
import Testing

@testable import Put

extension SyncEligibilityTests {
	@Test func stableIDUpsertsAreIdempotentAndRemoteImportsSkipContentDedupe()
		async throws
	{
		let harness = try CaptureHarness()
		let store = harness.store
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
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
		let firstRegisterID = try #require(
			store.clipboardHistoryRegisters().first?.id
		)
		#expect(try #require(first).isCaptured)
		await model.waitForRefresh()
		#expect(
			Set(factory.transports[0].remoteSnapshot.registers.map(\.id)).count
				== 1
		)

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
		#expect(
			try store.registers().map(\.id).filter { $0 == remoteFirstID }.count
				== 1
		)
		#expect(
			try store.register(id: remoteFirstID)?.text == "same remote content"
		)
		#expect(
			try store.register(id: remoteSecondID)?.text
				== "same remote content"
		)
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
