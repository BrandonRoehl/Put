import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct ShortcutsIntegrationTests {
	@Test func quickPasteModifierSettingsFollowClosedAndOpenLifecycle() throws {
		let store = try ShortcutFixtures.makeStore()
		let registrar = FakeShortcutRegistrar()
		var isOpen = false
		let manager = QuickPasteHotKeyManager(registrar: registrar) { _ in }
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in },
			onQuickPasteModifierChange: { modifier in
				manager.modifierDidChange(to: modifier, isOpen: isOpen)
			}
		)

		#expect(model.quickPasteModifier == .command)
		#expect(registrar.quickPasteIDs.isEmpty)
		#expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

		model.setQuickPasteModifier(.option)
		#expect(try store.quickPasteModifier() == .option)
		#expect(registrar.quickPasteIDs.isEmpty)
		#expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

		isOpen = true
		manager.overlayDidOpen(modifier: model.quickPasteModifier)
		#expect(registrar.quickPasteIDs == Array(100...108))
		for id in UInt32(100)...UInt32(108) {
			#expect(
				registrar.activeBindings[id]?.modifiers == UInt32(optionKey)
			)
		}

		model.setQuickPasteModifier(.control)
		#expect(try store.quickPasteModifier() == .control)
		#expect(registrar.quickPasteIDs == Array(100...108))
		for id in UInt32(100)...UInt32(108) {
			#expect(
				registrar.activeBindings[id]?.modifiers == UInt32(controlKey)
			)
		}
		#expect(
			Set(registrar.unregisteredIDs).isSuperset(
				of: Set(Array(UInt32(100)...UInt32(108)))
			)
		)

		manager.overlayDidClose()
		isOpen = false
		#expect(registrar.quickPasteIDs.isEmpty)
		let historyCount = registrar.registerCalls.count
		model.setQuickPasteModifier(.command)
		#expect(try store.quickPasteModifier() == .command)
		#expect(registrar.quickPasteIDs.isEmpty)
		#expect(registrar.registerCalls.count == historyCount)
	}
}
