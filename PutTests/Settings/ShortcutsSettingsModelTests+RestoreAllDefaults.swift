import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension ShortcutsSettingsModelTests {
	@Test func restoreDefaultsRebindsClearedAndChangedShortcuts() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)

		#expect(!model.canRestoreDefaultBindings)

		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		model.clearBinding(for: .showNextRegisterBin)
		#expect(model.canRestoreDefaultBindings)

		model.restoreDefaultBindings()

		#expect(!model.canRestoreDefaultBindings)
		#expect(model.hotKeyMessage == nil)
		for action in HotKeyAction.allCases {
			#expect(model.bindings[action] == action.defaultBinding)
			#expect(
				try store.hotKeyBinding(for: action) == action.defaultBinding
			)
			#expect(
				registrar.activeBindings[action.globalHotKeyID]
					== action.defaultBinding
			)
		}
	}

	@Test func restoreDefaultsUndoesSwappedShortcuts() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)

		// Swap: move next off its default, activate takes it, then next takes
		// activate's default.
		model.beginRecording(for: .showNextRegisterBin)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_RightBracket),
			modifierFlags: [.command]
		)
		model.beginRecording(for: .showNextRegisterBin)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_V),
			modifierFlags: [.command, .shift]
		)
		#expect(model.bindings[.activatePut] == .showNextRegisterBinDefault)
		#expect(model.bindings[.showNextRegisterBin] == .activatePutDefault)

		model.restoreDefaultBindings()

		#expect(!model.canRestoreDefaultBindings)
		#expect(model.hotKeyMessage == nil)
		for action in HotKeyAction.allCases {
			#expect(model.bindings[action] == action.defaultBinding)
			#expect(
				try store.hotKeyBinding(for: action) == action.defaultBinding
			)
			#expect(
				registrar.activeBindings[action.globalHotKeyID]
					== action.defaultBinding
			)
		}
	}

	@Test func restoreDefaultsReleasesBlockingDefaultHeldByAnotherRow() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)
		let changed = HotKeyBinding(
			keyCode: UInt32(kVK_ANSI_N),
			modifiers: UInt32(cmdKey | optionKey)
		)
		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		model.beginRecording(for: .showPreviousRegisterBin)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_V),
			modifierFlags: [.command, .shift]
		)
		#expect(model.bindings[.activatePut] == changed)
		#expect(model.bindings[.showPreviousRegisterBin] == .activatePutDefault)

		model.restoreDefaultBindings()

		#expect(!model.canRestoreDefaultBindings)
		#expect(model.hotKeyMessage == nil)
		for action in HotKeyAction.allCases {
			#expect(model.bindings[action] == action.defaultBinding)
			#expect(
				try store.hotKeyBinding(for: action) == action.defaultBinding
			)
			#expect(
				registrar.activeBindings[action.globalHotKeyID]
					== action.defaultBinding
			)
		}
	}

	@Test func restoreDefaultBindingsFailureRollsBackEarlierChanges() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)
		let changedActivate = HotKeyBinding(
			keyCode: UInt32(kVK_ANSI_N),
			modifiers: UInt32(cmdKey | optionKey)
		)
		let changedNext = HotKeyBinding(
			keyCode: UInt32(kVK_ANSI_M),
			modifiers: UInt32(cmdKey | optionKey)
		)
		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		model.beginRecording(for: .showNextRegisterBin)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_M),
			modifierFlags: [.command, .option]
		)
		registrar.failingBindings.insert(.showNextRegisterBinDefault)

		model.restoreDefaultBindings()

		#expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
		#expect(model.bindings[.activatePut] == changedActivate)
		#expect(model.bindings[.showNextRegisterBin] == changedNext)
		#expect(model.canRestoreDefaultBindings)
		#expect(try store.hotKeyBinding(for: .activatePut) == changedActivate)
		#expect(
			try store.hotKeyBinding(for: .showNextRegisterBin) == changedNext
		)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.activatePut]
				== changedActivate
		)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin]
				== changedNext
		)
	}
}
