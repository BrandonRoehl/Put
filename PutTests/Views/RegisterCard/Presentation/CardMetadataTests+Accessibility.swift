import AppKit
import Foundation
import Testing

@testable import Put

extension CardMetadataTests {
	@Test func mixedMultiItemUsesFirstKindItemCountPreviewAndAccessibility()
		throws
	{
		let mixed = try register(
			kind: .text,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, "first")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.png, "image")
				]),
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, "third")
				]),
			],
			text: "first\nthird"
		)
		let metadata = RegisterCardMetadata.make(for: mixed)
		#expect(metadata.kindLabel == "Text")
		#expect(metadata.symbolName == "text.page")
		#expect(metadata.template == .mixed)
		#expect(metadata.footerText == "3 items")
		#expect(metadata.isMultiItem)
		#expect(metadata.items.count == 3)
		#expect(metadata.plainProjectionCharacterCount == "first\nthird".count)
		#expect(metadata.accessibilityLabel == "Text, 3 items, Safari")
	}

	@Test func registerBinContextChipAddsRegisterBinNameToAccessibilityLabel()
		throws
	{
		let textRegister = try register(
			kind: .text,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, "Hello")
				])
			],
			text: "Hello"
		)
		let context = RegisterCardRegisterBinContext(
			registerBinID: UUID(),
			name: "Work",
			colorName: RegisterBinPalette.blue.rawValue
		)
		let withContext = RegisterCardMetadata.make(
			for: textRegister,
			registerBinContext: context
		)
		#expect(withContext.registerBinContext == context)
		#expect(withContext.registerBinContext?.palette == .blue)
		#expect(
			withContext.accessibilityLabel == "Text, 5 characters, Safari, Work"
		)

		let withoutContext = RegisterCardMetadata.make(for: textRegister)
		#expect(withoutContext.registerBinContext == nil)
		#expect(
			withoutContext.accessibilityLabel == "Text, 5 characters, Safari"
		)
	}
}
