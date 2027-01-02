import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayLockDismissalTests {
	enum DismissalPath: CaseIterable {
		case markDismissed
		case escape
		case outsideInteraction
		case commit
	}

	private let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeFixture(
		provider: FakeRegisterBinUnlockProvider,
		registrar: FakeHotKeyRegistrar? = nil
	) throws -> (
		store: SwiftDataPutStore,
		overlay: OverlayStore,
		controller: OverlayController,
		boardID: UUID
	) {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let board = try store.createRegisterBin(
			name: "Private",
			color: .purple,
			at: base.addingTimeInterval(1)
		)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: board.id,
			kind: .text,
			text: "Secret register",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Secret register")
			),
			isSyncEligible: true,
			captureTime: base.addingTimeInterval(2),
			entryTime: base.addingTimeInterval(2),
			updatedAt: base.addingTimeInterval(2)
		)
		try store.saveRegister(register)
		try store.setLockedRegisterBinIDs([board.id])
		try store.setLastViewedRegisterBinID(board.id)

		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container),
			unlockProvider: provider
		)
		let executor = CommitExecutor(
			pasteboard: FakePasteboard(),
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		let controller = OverlayController(
			store: overlay,
			menuController: AppMenuController(),
			commitExecutor: executor,
			quickPasteRegistrar: registrar
		)
		return (store, overlay, controller, board.id)
	}

	func mouseDown() -> OverlayMouseDown {
		OverlayMouseDown(timestamp: 10, location: CGPoint(x: 240, y: 100))
	}
	@Test func escapeBelongsToAuthenticationUntilThePromptCloses() async throws
	{
		let provider = FakeRegisterBinUnlockProvider()
		let registrar = FakeHotKeyRegistrar()
		let (_, overlay, controller, boardID) = try makeFixture(
			provider: provider,
			registrar: registrar
		)
		defer { controller.dismiss() }
		controller.present()
		let escape = GlobalHotKeyID.dismissOverlay
		#expect(registrar.actions[escape] != nil)

		overlay.selectRegisterBin(id: boardID)
		await provider.waitForRequest()
		#expect(registrar.actions[escape] == nil)
		provider.respond(.cancelled)
		await overlay.waitForPendingUnlock()

		controller.panel?.makeKey()
		#expect(controller.isOpen)
		registrar.fire(id: escape)
		#expect(!controller.isOpen)
		#expect(registrar.actions[escape] == nil)
	}

	@Test func authenticationClicksKeepBinUsableUntilNextOutsideClick()
		async throws
	{
		let provider = FakeRegisterBinUnlockProvider()
		let (_, overlay, controller, boardID) = try makeFixture(
			provider: provider
		)
		defer { controller.dismiss() }
		controller.present()
		overlay.selectRegisterBin(id: boardID)
		await provider.waitForRequest()

		controller.handleOutsideMouseDown(mouseDown())
		#expect(controller.isOpen)
		#expect(!overlay.isRegisterBinAccessible(boardID))
		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.selectedRegister?.text == "Secret register")
		#expect(controller.isOpen)
		#expect(overlay.activeRegisterBinID == boardID)
		#expect(overlay.isRegisterBinSessionUnlocked(boardID))

		controller.handleOutsideMouseDown(mouseDown())
		#expect(!controller.isOpen)
		#expect(!overlay.isRegisterBinAccessible(boardID))
	}
}
