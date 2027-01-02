import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension ShortcutsIntegrationTests {
	@Test
	func plainTextModePersistsUpdatesOverlayLiveAndCombinesWithQuickPaste()
		async throws
	{
		let store = try ShortcutFixtures.makeStore()
		let (register, snapshot) = try ShortcutFixtures.richRegister()
		try store.saveRegister(register)
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		let pasteboard = FakePasteboard()
		let registrar = FakeShortcutRegistrar()
		var flags: NSEvent.ModifierFlags = [.command, .option]
		let controller = ShortcutFixtures.makeController(
			store: overlay,
			registrar: registrar,
			pasteboard: pasteboard,
			flags: { flags }
		)
		overlay.onCommit = { controller.commit($0) }
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { _ in },
			onQuickPasteModifierChange: { controller.quickPasteModifier = $0 },
			onPlainTextModifierChange: { controller.plainTextModifier = $0 }
		)
		await overlay.presentForTesting()
		#expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

		model.setPlainTextModifier(.option)
		#expect(try store.plainTextModifier() == .option)
		#expect(controller.plainTextModifier == .option)
		#expect(overlay.plainTextModifier == .option)
		#expect(Set(registrar.activeBindings.keys) == [1, 2, 3])
		#expect(overlay.isPlainTextModifierHeld)
		#expect(overlay.isQuickPasteModifierHeld)
		#expect(overlay.activePlainTextGlyph == "character.text.justify")
		#expect(overlay.quickPasteBadge(for: 1) == "⌘1")

		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))
		await overlay.presentForTesting()
		controller.handleQuickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

		model.setPlainTextModifier(.control)
		#expect(overlay.plainTextModifier == .control)
		#expect(!overlay.isPlainTextModifierHeld)
		#expect(overlay.activePlainTextGlyph == nil)
		#expect(overlay.quickPasteBadge(for: 1) == "⌘1")
		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == snapshot)

		model.setQuickPasteModifier(.option)
		#expect(controller.quickPasteModifier == .option)
		flags = [.control, .option]
		await overlay.presentForTesting()
		overlay.updateModifierFlags(flags)
		#expect(overlay.activePlainTextGlyph == "character.text.justify")
		#expect(overlay.quickPasteBadge(for: 1) == "⌥1")
		controller.handleQuickPaste(slot: 1)
		await overlay.waitForPendingRegisterAction()
		await controller.waitForPendingCommit()
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))
	}
}
