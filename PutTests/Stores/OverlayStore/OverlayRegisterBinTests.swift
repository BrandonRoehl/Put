import Foundation
import Testing

@testable import Put

struct OverlayRegisterBinTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func makeOverlay(store: SwiftDataPutStore) -> OverlayStore {
		OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
	}

	func saveText(
		_ text: String,
		on boardID: UUID,
		at date: Date,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(register)
		return register
	}

	func seedThreeBoards() throws -> (
		store: SwiftDataPutStore,
		boardA: RegisterBinSnapshot,
		boardB: RegisterBinSnapshot
	) {
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .red,
			at: base.addingTimeInterval(1)
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .blue,
			at: base.addingTimeInterval(2)
		)
		_ = try saveText("H1", on: historyID, at: base, in: store)
		_ = try saveText(
			"A1",
			on: boardA.id,
			at: base.addingTimeInterval(10),
			in: store
		)
		_ = try saveText(
			"B1",
			on: boardB.id,
			at: base.addingTimeInterval(20),
			in: store
		)
		return (store, boardA, boardB)
	}

	@Test func cyclingWrapsAndClosedShortcutOpensOverlayOnTargetRegisterBin()
		async throws
	{
		let (store, boardA, boardB) = try seedThreeBoards()
		let overlay = makeOverlay(store: store)

		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["H1"])
		#expect(overlay.selectedRegister?.text == "H1")

		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == boardA.id)
		#expect(overlay.registers.map(\.text) == ["A1"])
		#expect(overlay.selectedRegister?.text == "A1")

		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == boardB.id)
		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		overlay.showPreviousRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == boardB.id)

		overlay.markDismissed()
		#expect(!overlay.isPresented)
		overlay.showNextRegisterBin()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.isPresented)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(overlay.registers.map(\.text) == ["H1"])
		#expect(overlay.selectedRegister?.text == "H1")
		#expect(try store.lastViewedRegisterBinID() == historyID)
	}

	@Test func lastViewedRegisterBinPersistsDeviceLocallyAndDefaultsToHistory()
		async throws
	{
		let (store, boardA, _) = try seedThreeBoards()
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		#expect(overlay.activeRegisterBinID == historyID)
		overlay.selectRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(try store.lastViewedRegisterBinID() == boardA.id)

		overlay.markDismissed()
		let reopened = makeOverlay(store: store)
		await reopened.presentForTesting()
		#expect(reopened.activeRegisterBinID == boardA.id)
		#expect(reopened.registers.map(\.text) == ["A1"])
		#expect(reopened.selectedRegister?.text == "A1")

		let freshStore = try makeStore()
		_ = try freshStore.createRegisterBin(name: "X", color: .gray, at: base)
		let freshOverlay = makeOverlay(store: freshStore)
		await freshOverlay.presentForTesting()
		#expect(freshOverlay.activeRegisterBinID == historyID)
		#expect(freshOverlay.emptyState == .clipboardHistory)

		let manualLaunch = makeOverlay(store: store)
		await manualLaunch.presentForTesting(preferClipboardHistory: true)
		#expect(manualLaunch.activeRegisterBinID == historyID)
		#expect(try store.lastViewedRegisterBinID() == historyID)
	}
}
