import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct QuickPasteTests {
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

	func textRegister(_ text: String, at time: TimeInterval)
		-> RegisterSnapshot
	{
		let date = base.addingTimeInterval(time)
		return RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}

	func makeController(
		store: OverlayStore,
		flags: @escaping () -> NSEvent.ModifierFlags,
		pasteboard: FakePasteboard,
		registrar: (any HotKeyRegistering)? = nil
	) -> OverlayController {
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		return OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: executor,
			modifierFlagsProvider: flags,
			quickPasteRegistrar: registrar
		)
	}
}
