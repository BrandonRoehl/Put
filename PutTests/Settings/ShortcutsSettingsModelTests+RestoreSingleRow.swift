import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension ShortcutsSettingsModelTests {
	@Test func restoreDefaultBindingRestoresOnlySelectedRow() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)
		let originalNext = HotKeyBinding.showNextRegisterBinDefault

		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		model.clearBinding(for: .showNextRegisterBin)
		#expect(
			model.rows.first { $0.action == .activatePut }?.canRestoreDefault
				== true
		)
		#expect(
			model.rows.first { $0.action == .showNextRegisterBin }?
				.canRestoreDefault == true
		)
		#expect(
			model.rows.first { $0.action == .showPreviousRegisterBin }?
				.canRestoreDefault == false
		)

		model.restoreDefaultBinding(for: .showNextRegisterBin)

		#expect(model.bindings[.showNextRegisterBin] == originalNext)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin]
				== originalNext
		)
		#expect(
			try store.hotKeyBinding(for: .showNextRegisterBin) == originalNext
		)
		#expect(
			model.rows.first { $0.action == .showNextRegisterBin }?
				.canRestoreDefault == false
		)
		#expect(
			model.rows.first { $0.action == .activatePut }?.canRestoreDefault
				== true
		)
		#expect(model.bindings[.activatePut] != .activatePutDefault)

		model.restoreDefaultBinding(for: .activatePut)
		#expect(model.bindings[.activatePut] == .activatePutDefault)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.activatePut]
				== .activatePutDefault
		)
		#expect(
			try store.hotKeyBinding(for: .activatePut) == .activatePutDefault
		)
		#expect(!model.canRestoreDefaultBindings)
	}

	@Test func restoreDefaultBindingReleasesAnotherRowsHold() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in }
		)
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
		#expect(model.bindings[.showNextRegisterBin] == .activatePutDefault)

		model.restoreDefaultBinding(for: .activatePut)

		#expect(model.hotKeyMessage == nil)
		#expect(model.bindings[.activatePut] == .activatePutDefault)
		#expect(model.bindings[.showNextRegisterBin] == nil)
		#expect(
			try store.hotKeyBinding(for: .activatePut) == .activatePutDefault
		)
		#expect(try store.hotKeyBinding(for: .showNextRegisterBin) == nil)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.activatePut]
				== .activatePutDefault
		)
		#expect(
			registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == nil
		)
		#expect(
			model.rows.first { $0.action == .showNextRegisterBin }?
				.canRestoreDefault == true
		)
	}

	@Test func restoreDefaultBindingFailureKeepsPreviousBinding() throws {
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
		registrar.failingBindings.insert(.activatePutDefault)

		model.restoreDefaultBinding(for: .activatePut)

		#expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
		#expect(model.bindings[.activatePut] == changed)
		#expect(
			model.rows.first { $0.action == .activatePut }?.canRestoreDefault
				== true
		)
		#expect(try store.hotKeyBinding(for: .activatePut) == changed)
		#expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == changed)
	}
}
