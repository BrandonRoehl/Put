import Foundation
import Testing

@testable import Put

struct CaptureAdmissionIntegrationTests {
	private let base = CaptureTestSupport.baseTime

	@Test func captureAndCoalescingCompleteWithoutCallingTrim() async throws {
		let canonical = try StorageFixtures.makeStore()
		try canonical.saveRegisterBin(.clipboardHistory(updatedAt: base))
		try canonical.setSetting("1", forKey: HistoryCapacity.settingKey)
		let store = TrimThrowingPutStore(base: canonical)
		let harness = try FileCaptureHarness(
			storageMode: .reference,
			store: store
		)

		let capture = await harness.copySnapshot(.plainText("A"), at: base)
		let registerID = try #require(capture?.registerID)
		#expect(capture == .captured(registerID))
		#expect(try canonical.clipboardHistoryRegisters().map(\.text) == ["A"])

		let coalesced = await harness.copySnapshot(
			.plainText("A"),
			at: base.addingTimeInterval(30),
			app: CaptureTestSupport.notes
		)
		#expect(coalesced == .coalesced(registerID))
		let refreshed = try #require(try canonical.register(id: registerID))
		#expect(refreshed.captureTime == base.addingTimeInterval(30))
		#expect(refreshed.entryTime == base.addingTimeInterval(30))
		#expect(refreshed.updatedAt == base.addingTimeInterval(30))
		#expect(refreshed.sourceAppBundleID == "com.apple.Notes")
		#expect(
			try StorageFixtures.persistedRegisters(of: canonical).count == 1
		)
	}

	@Test func captureCoalescingReadsOnlyTheNewestHistoryRegister() async throws
	{
		let canonical = try StorageFixtures.makeStore()
		try canonical.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let store = TrimThrowingPutStore(base: canonical)
		let harness = try FileCaptureHarness(
			storageMode: .reference,
			store: store
		)

		let first = await harness.copySnapshot(.plainText("A"), at: base)
		let registerID = try #require(first?.registerID)
		let second = await harness.copySnapshot(
			.plainText("A"),
			at: base.addingTimeInterval(30)
		)

		#expect(second == .coalesced(registerID))
		#expect(store.newestReadCount == 2)
		#expect(store.fullHistoryReadCount == 0)
	}

	@Test func coalescingCaptureAppliesCapacityInSameAdmission() async throws {
		let harness = try CaptureHarness()
		let aID = try #require((await harness.copy("A", at: base))?.registerID)
		_ = await harness.copy("B", at: base.addingTimeInterval(1))
		let cID = try #require(
			(await harness.copy("C", at: base.addingTimeInterval(2)))?
				.registerID
		)
		try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)

		let outcome = await harness.copy(
			"C",
			at: base.addingTimeInterval(30),
			app: CaptureTestSupport.notes
		)

		#expect(outcome == .coalesced(cID))
		let history = try harness.store.clipboardHistoryRegisters()
		#expect(history.map(\.id) == [cID, history[1].id])
		#expect(history.map(\.text) == ["C", "B"])
		let newest = try #require(history.first)
		#expect(newest.captureTime == base.addingTimeInterval(30))
		#expect(newest.entryTime == base.addingTimeInterval(30))
		#expect(newest.updatedAt == base.addingTimeInterval(30))
		#expect(newest.sourceAppName == "Notes")
		#expect(try harness.store.register(id: aID) == nil)
		let persisted = try StorageFixtures.persistedRegisters(
			of: harness.store
		)
		#expect(persisted.map(\.text) == ["C", "B"])
	}

	@Test func captureOverflowEvictsOldestAndLeavesCustomRegisterBinsUntouched()
		async throws
	{
		let harness = try CaptureHarness()
		let custom = try harness.store.createRegisterBin(
			name: "Keep",
			color: .purple,
			at: base
		)
		try harness.store.setSetting("2", forKey: HistoryCapacity.settingKey)
		for index in 0..<3 {
			try harness.store.saveRegister(
				RegisterSnapshot(
					id: UUID(),
					registerBinID: custom.id,
					kind: .text,
					text: "custom \(index)",
					isSyncEligible: true,
					captureTime: base,
					entryTime: base.addingTimeInterval(Double(index)),
					updatedAt: base
				)
			)
		}
		let old = try #require(
			(await harness.copy("Old", at: base))?.registerID
		)
		let keep = try #require(
			(await harness.copy("Keep", at: base.addingTimeInterval(1)))?
				.registerID
		)
		let newest = try #require(
			(await harness.copy("Newest", at: base.addingTimeInterval(2)))?
				.registerID
		)

		#expect(
			try StorageFixtures.persistedRegisters(of: harness.store)
				.filter {
					$0.registerBinID == RegisterBinIdentifiers.clipboardHistory
				}
				.map(\.id) == [newest, keep]
		)
		#expect(try harness.store.register(id: old) == nil)
		#expect(
			try harness.store.registers(onRegisterBin: custom.id).count == 3
		)
	}
}
