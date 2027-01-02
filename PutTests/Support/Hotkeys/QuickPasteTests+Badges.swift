import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension QuickPasteTests {
	@Test func quickPasteBadgesAndPlainTextGlyphFollowHeldModifiers()
		async throws
	{
		let registers = (0..<10).map { index in
			textRegister("Register \(index)", at: TimeInterval(index))
		}
		let overlay = OverlayStore(
			loader: LocalRegisterLoader(registers: registers)
		)
		await overlay.presentForTesting()

		#expect(overlay.quickPasteModifier == .command)
		#expect(overlay.quickPasteBadge(for: 1) == nil)
		#expect(overlay.activePlainTextGlyph == nil)

		overlay.updateModifierFlags([.command])
		#expect(overlay.isQuickPasteModifierHeld)
		#expect(!overlay.isPlainTextModifierHeld)
		#expect(overlay.quickPasteBadge(for: 1) == "⌘1")
		#expect(overlay.quickPasteBadge(for: 9) == "⌘9")
		#expect(overlay.quickPasteBadge(for: 10) == nil)
		#expect(overlay.quickPasteBadge(for: 0) == nil)
		#expect(overlay.activePlainTextGlyph == nil)

		overlay.updateModifierFlags([.command, .shift])
		#expect(overlay.isQuickPasteModifierHeld)
		#expect(overlay.isPlainTextModifierHeld)
		#expect(overlay.activePlainTextGlyph == "character.text.justify")
		#expect(overlay.quickPasteBadge(for: 2) == "⌘2")

		overlay.alwaysPastePlainText = true
		#expect(overlay.activePlainTextGlyph == nil)
		overlay.alwaysPastePlainText = false
		#expect(overlay.activePlainTextGlyph == "character.text.justify")

		overlay.quickPasteModifier = .option
		overlay.updateModifierFlags([.option, .shift])
		#expect(overlay.quickPasteBadge(for: 3) == "⌥3")
		#expect(overlay.activePlainTextGlyph == "character.text.justify")
		#expect(
			overlay.selectedRegisterID == overlay.visibleRegisters.first?.id
		)

		overlay.updateModifierFlags([])
		#expect(overlay.quickPasteBadge(for: 1) == nil)
		#expect(overlay.activePlainTextGlyph == nil)
		#expect(overlay.visibleRegisters.count == 10)
		#expect(
			overlay.selectedRegisterID == overlay.visibleRegisters.first?.id
		)
	}

	@Test func cardMetadataShowsQuickBadgePlainGlyphAndIntactCounts() throws {
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: "Café",
			sourceAppName: "Notes",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		let metadata = RegisterCardMetadata.make(
			for: register,
			quickPasteBadge: "⌘1",
			plainTextModifierGlyph: "character.text.justify"
		)
		#expect(metadata.footerText == "4 characters")
		#expect(metadata.quickPasteBadge == "⌘1")
		#expect(metadata.plainTextModifierGlyph == nil)
		#expect(metadata.accessibilityLabel == "Text, 4 characters, Notes")

		let plain = RegisterCardMetadata.make(for: register)
		#expect(plain.quickPasteBadge == nil)
		#expect(plain.plainTextModifierGlyph == nil)
		#expect(plain.footerText == "4 characters")
	}
}
