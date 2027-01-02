import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayPreviewTests {
	let base = CaptureTestSupport.baseTime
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
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(register)
		return register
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
			commitExecutor: executor,
			plainTextModifier: .shift,
			quickPasteModifier: .command,
			modifierFlagsProvider: { [] }
		)
	}

	func keyEvent(
		keyCode: UInt16,
		characters: String = "",
		modifiers: NSEvent.ModifierFlags = [],
		isARepeat: Bool = false
	) throws -> NSEvent {
		try #require(
			NSEvent.keyEvent(
				with: .keyDown,
				location: .zero,
				modifierFlags: modifiers,
				timestamp: 0,
				windowNumber: 0,
				context: nil,
				characters: characters,
				charactersIgnoringModifiers: characters,
				isARepeat: isARepeat,
				keyCode: keyCode
			)
		)
	}
	func makeOverlay(
		_ store: SwiftDataPutStore,
		onCommit: @escaping (RegisterSnapshot) -> Void = { _ in }
	) async throws -> (OverlayStore, RegisterSnapshot) {
		let alpha = try saveText("Alpha", at: 2, in: store)
		_ = try saveText("Beta", at: 1, in: store)
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container),
			onCommit: onCommit
		)
		await overlay.presentForTesting()
		#expect(overlay.selectedRegisterID == alpha.id)
		return (overlay, alpha)
	}
	@Test func spaceOpensAndClosesPreviewForSelectedRegister() async throws {
		let store = try makeStore()
		let (overlay, alpha) = try await makeOverlay(store)
		let controller = makeController(store: overlay)

		let space = try keyEvent(keyCode: 49, characters: " ")
		#expect(controller.handleLocalKeyDown(space) == nil)
		#expect(overlay.isPreviewPresented)
		#expect(overlay.previewRegisterID == alpha.id)

		let secondSpace = try keyEvent(keyCode: 49, characters: " ")
		#expect(controller.handleLocalKeyDown(secondSpace) == nil)
		#expect(!overlay.isPreviewPresented)
	}

	@Test func spacedSpaceWithModifierDoesNotOpenPreview() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		let controller = makeController(store: overlay)

		let shiftedSpace = try keyEvent(
			keyCode: 49,
			characters: " ",
			modifiers: [.shift]
		)
		#expect(controller.handleLocalKeyDown(shiftedSpace) === shiftedSpace)
		#expect(!overlay.isPreviewPresented)
	}

	@Test func focusedSearchReceivesSpaceAsText() async throws {
		let store = try makeStore()
		let (overlay, _) = try await makeOverlay(store)
		overlay.toggleSearch()
		let controller = makeController(store: overlay)

		let space = try keyEvent(keyCode: 49, characters: " ")
		#expect(controller.handleLocalKeyDown(space) === space)
		#expect(!overlay.isPreviewPresented)
	}

	@Test func spaceWithoutSelectionOpensNoPreview() async throws {
		let store = try makeStore()
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		await overlay.presentForTesting()
		let controller = makeController(store: overlay)

		let space = try keyEvent(keyCode: 49, characters: " ")
		_ = controller.handleLocalKeyDown(space)
		#expect(!overlay.isPreviewPresented)
	}
}
