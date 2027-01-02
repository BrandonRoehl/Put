import Foundation
import Testing

@testable import Put

struct OverlaySearchTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

	func rep(_ type: String, _ data: Data)
		-> PasteboardRepresentationSnapshot
	{
		PasteboardRepresentationSnapshot(type: type, data: data)
	}

	func rep(_ type: String, _ string: String)
		-> PasteboardRepresentationSnapshot
	{
		rep(type, Data(string.utf8))
	}

	func save(
		_ register: RegisterSnapshot,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		try store.saveRegister(register)
		return register
	}

	func textRegister(
		_ text: String,
		time: TimeInterval,
		sourceApp: String? = nil,
		boardID: UUID? = nil
	) -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		return RegisterSnapshot(
			id: UUID(),
			registerBinID: boardID ?? historyID,
			kind: .text,
			text: text,
			sourceAppName: sourceApp,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}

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

	func makeController(store: OverlayStore) -> OverlayController {
		let executor = CommitExecutor(
			pasteboard: FakePasteboard(),
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		return OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: executor
		)
	}

	@Test
	func deletingOrMovingWhileFilteredKeepsSelectionAndFallsBackToNeighbor()
		async throws
	{
		let store = try makeStore()
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .purple,
			at: base
		)
		let newest = try save(textRegister("Newest", time: 3), in: store)
		let middle = try save(textRegister("Middle", time: 2), in: store)
		let oldest = try save(textRegister("Oldest", time: 1), in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.selectNext()
		#expect(overlay.selectedRegisterID == middle.id)

		await overlay.updateSearchForTesting("newest")
		#expect(overlay.visibleRegisters.map(\.id) == [newest.id])
		#expect(overlay.selectedRegisterID == newest.id)
		try overlay.moveRegister(id: middle.id, to: custom.id)
		await overlay.loadVisibleRegistersForTesting()

		#expect(
			overlay.activeRegisterSummaries.map(\.id) == [newest.id, oldest.id]
		)
		#expect(overlay.selectedRegisterID == newest.id)
		#expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

		await overlay.updateSearchForTesting("newest")
		try overlay.deleteRegister(id: newest.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterSummaries.map(\.id) == [oldest.id])
		#expect(overlay.selectedRegisterID == oldest.id)
		#expect(overlay.visibleRegisters.isEmpty)

		await overlay.updateSearchForTesting("")
		#expect(overlay.selectedRegister?.text == "Oldest")

		let secondStore = try makeStore()
		let alpha = try save(textRegister("Alpha", time: 3), in: secondStore)
		let beta = try save(textRegister("Beta", time: 2), in: secondStore)
		let gamma = try save(textRegister("Gamma", time: 1), in: secondStore)
		let secondOverlay = makeOverlay(store: secondStore)
		await secondOverlay.presentForTesting()
		secondOverlay.selectNext()
		secondOverlay.selectNext()
		#expect(secondOverlay.selectedRegister?.text == "Gamma")

		await secondOverlay.updateSearchForTesting("alpha")
		#expect(secondOverlay.visibleRegisters.map(\.id) == [alpha.id])
		#expect(secondOverlay.selectedRegisterID == alpha.id)
		try secondOverlay.deleteRegister(id: alpha.id)
		await secondOverlay.loadVisibleRegistersForTesting()
		#expect(
			secondOverlay.activeRegisterSummaries.map(\.id) == [
				beta.id, gamma.id,
			]
		)
		#expect(secondOverlay.selectedRegisterID == beta.id)

		await secondOverlay.updateSearchForTesting("")
		#expect(secondOverlay.selectedRegister?.text == "Beta")
	}

	@Test func reloadWhileFilteredFallsBackToFullListNeighbor() async throws {
		let store = try makeStore()
		let newest = try save(textRegister("Newest", time: 3), in: store)
		let middle = try save(textRegister("Middle", time: 2), in: store)
		let oldest = try save(textRegister("Oldest", time: 1), in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.selectNext()
		#expect(overlay.selectedRegisterID == middle.id)
		await overlay.updateSearchForTesting("newest")
		#expect(overlay.visibleRegisters.map(\.text) == ["Newest"])
		#expect(overlay.selectedRegisterID == newest.id)

		try store.deleteRegister(id: middle.id)
		await overlay.reloadRegistersForTesting()

		#expect(
			overlay.activeRegisterSummaries.map(\.id) == [newest.id, oldest.id]
		)
		#expect(overlay.selectedRegisterID == newest.id)
		#expect(overlay.visibleRegisters.map(\.text) == ["Newest"])

		try store.deleteRegister(id: newest.id)
		await overlay.reloadRegistersForTesting()
		#expect(overlay.activeRegisterSummaries.map(\.id) == [oldest.id])
		#expect(overlay.selectedRegisterID == oldest.id)
		#expect(overlay.visibleRegisters.isEmpty)
	}
}
