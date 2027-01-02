import AppKit
import Foundation
import Testing

@testable import Put

extension CardMetadataTests {
	@Test
	func
		singleTextRichAndLinkMetadataUseCorrectSymbolsTemplatesAndGraphemeCounts()
		throws
	{
		let textString = "Cafe\u{301} 👍"
		let textRegister = try register(
			kind: .text,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.utf8PlainText, textString)
				])
			],
			text: textString
		)
		let text = RegisterCardMetadata.make(for: textRegister)
		#expect(text.kindLabel == "Text")
		#expect(text.symbolName == "text.page")
		#expect(text.template == .plainText)
		#expect(text.footerText == "\(textString.count) characters")
		#expect(text.plainProjectionCharacterCount == textString.count)
		#expect(
			text.accessibilityLabel
				== "Text, \(textString.count) characters, Safari"
		)

		let richText = try register(
			kind: .richText,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.rtf, "rtf-bytes"),
					rep(PasteboardTypeName.utf8PlainText, "Hello rich"),
				])
			],
			text: "Hello rich"
		)
		let rich = RegisterCardMetadata.make(for: richText)
		#expect(rich.kindLabel == "Rich Text")
		#expect(rich.symbolName == "richtext.page")
		#expect(rich.template == .richText)
		#expect(rich.footerText == "10 characters")
		if case .richText(let data, let plain) = try #require(rich.items.first)
		{
			#expect(data != nil)
			#expect(plain == "Hello rich")
		} else {
			Issue.record("Expected rich text preview item")
		}

		let linkRegister = try register(
			kind: .link,
			items: [
				PasteboardItemSnapshot(representations: [
					rep(PasteboardTypeName.url, "https://example.com")
				])
			],
			text: "https://example.com"
		)
		let link = RegisterCardMetadata.make(for: linkRegister)
		#expect(link.kindLabel == "Link")
		#expect(link.symbolName == "link")
		#expect(link.template == .link)
		#expect(
			link.footerText
				== "\(("https://example.com" as String).count) characters"
		)
		if case .link(let urlText) = try #require(link.items.first) {
			#expect(urlText == "https://example.com")
		} else {
			Issue.record("Expected link preview item")
		}
	}
}
