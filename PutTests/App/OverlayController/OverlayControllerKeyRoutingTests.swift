import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayControllerKeyRoutingTests {
	private let base = CaptureTestSupport.baseTime
	private let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func saveText(
		_ text: String,
		at time: TimeInterval,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: text,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText(text)
			),
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(register)
		return register
	}

	func makeOverlay(
		store: SwiftDataPutStore,
		onCommit: ((RegisterSnapshot) -> Void)? = nil
	) -> OverlayStore {
		OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container),
			onCommit: onCommit
		)
	}

	func makeController(
		store: OverlayStore,
		flags: @escaping () -> NSEvent.ModifierFlags = { [] },
		plainTextModifier: PlainTextModifier = .shift,
		quickPasteModifier: PlainTextModifier = .command
	) -> OverlayController {
		let executor = CommitExecutor(
			pasteboard: FakePasteboard(),
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		return OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: executor,
			plainTextModifier: plainTextModifier,
			quickPasteModifier: quickPasteModifier,
			modifierFlagsProvider: flags
		)
	}

	func keyEvent(
		keyCode: UInt16,
		characters: String = "",
		windowNumber: Int = 0,
		modifiers: NSEvent.ModifierFlags = []
	) throws -> NSEvent {
		try #require(
			NSEvent.keyEvent(
				with: .keyDown,
				location: .zero,
				modifierFlags: modifiers,
				timestamp: 0,
				windowNumber: windowNumber,
				context: nil,
				characters: characters,
				charactersIgnoringModifiers: characters,
				isARepeat: false,
				keyCode: keyCode
			)
		)
	}
	@Test func anotherPutWindowKeepsItsKeysAndSuspendsQuickPaste() throws {
		let registrar = FakeHotKeyRegistrar()
		let controller = OverlayController(
			store: OverlayStore(loader: LocalRegisterLoader()),
			menuController: AppMenuController(),
			commitExecutor: CommitExecutor(
				pasteboard: FakePasteboard(),
				toastPresenter: FakeToastPresenter(),
				recordOwnWrite: { _ in }
			),
			quickPasteRegistrar: registrar
		)
		controller.present()
		defer { controller.dismiss() }
		let panel = try #require(controller.panel)
		let settings = NSPanel(
			contentRect: NSRect(x: 100, y: 400, width: 200, height: 100),
			styleMask: [.titled, .nonactivatingPanel],
			backing: .buffered,
			defer: false
		)
		defer { settings.orderOut(nil) }
		settings.makeKeyAndOrderFront(nil)
		#expect(registrar.actions.isEmpty)
		for code: UInt16 in [51, 36, 53, 49, 124] {
			let event = try keyEvent(
				keyCode: code,
				windowNumber: settings.windowNumber
			)
			#expect(controller.handleLocalKeyDown(event) === event)
		}
		#expect(controller.isOpen)
		panel.makeKeyAndOrderFront(nil)
		#expect(registrar.actions.count == 10)
		registrar.fire(id: GlobalHotKeyID.dismissOverlay)
		#expect(!controller.isOpen)
		#expect(registrar.actions.isEmpty)
	}

	@Test func modifiedTypingStillUsesRegisterShortcutsWhenSearchClosed()
		async throws
	{
		let store = try makeStore()
		_ = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)

		let commandC = try keyEvent(
			keyCode: UInt16(kVK_ANSI_C),
			characters: "c",
			modifiers: .command
		)
		#expect(controller.handleLocalKeyDown(commandC) == nil)
		#expect(!overlay.isSearchExpanded)
		#expect(overlay.searchQuery.isEmpty)
	}
}
