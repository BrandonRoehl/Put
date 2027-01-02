import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct OverlayMultiSelectTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore(texts: [String]) throws -> (
		store: SwiftDataPutStore,
		ids: [UUID]
	) {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		var ids: [UUID] = []
		for (index, text) in texts.enumerated() {
			let date = base.addingTimeInterval(Double(texts.count - index))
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
			ids.append(register.id)
		}
		return (store, ids)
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
			modifierFlagsProvider: { [] }
		)
	}

	func keyEvent(
		keyCode: UInt16,
		characters: String = "",
		modifiers: NSEvent.ModifierFlags = []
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
				isARepeat: false,
				keyCode: keyCode
			)
		)
	}

	@Test func cardAccessibilityExposesSelectedAndFocusedState() {
		#expect(
			RegisterCardAccessibilityState(isSelected: false, isFocused: false)
				.value
				== ""
		)
		#expect(
			RegisterCardAccessibilityState(isSelected: true, isFocused: false)
				.value
				== "Selected"
		)
		#expect(
			RegisterCardAccessibilityState(isSelected: true, isFocused: true)
				.value
				== "Focused"
		)
	}
}
