import Foundation
import Testing

@testable import Put

extension SearchMatchHighlightTests {
	@Test func denseUnicodeCardExcerptBoundsFormattedText() async throws {
		let text = String(repeating: "é", count: 8_000)
		let excerpt = try await SearchMatchHighlight.prepareCard(
			.plain(text),
			query: "e",
			locale: Locale(identifier: "en_US"),
			leadInCharacters: 26,
			characterLimit: 128
		)
		#expect(
			String(excerpt.characters) == String(repeating: "é", count: 128)
				+ "…"
		)
		#expect(excerpt.runs.first?.backgroundColor != nil)
		#expect(text.count == 8_000)
	}

	@Test func lateCardMatchPreservesRichAttributesAndFullSnapshot()
		async throws
	{
		let text =
			String(repeating: "ahead of the match\n", count: 10_000)
			+ "nearby Café tail"
		let snapshot = PasteboardSnapshot.plainText(text)
		var rich = AttributedString(text)
		rich.link = URL(string: "https://example.com")
		let excerpt = try await SearchMatchHighlight.prepareCard(
			.rich(rich),
			query: "cafe",
			locale: Locale(identifier: "en_US"),
			leadInCharacters: 7,
			characterLimit: 40
		)
		#expect(String(excerpt.characters) == "…nearby Café tail")
		#expect(
			excerpt.runs.first { $0.backgroundColor != nil }?.link == rich.link
		)
		#expect(snapshot.plainTextProjection == text)
		#expect(String(rich.characters) == text)
	}

	@Test func emptyQueryKeepsPlainPreviewAndBoundsCardWithoutHighlights()
		async throws
	{
		let text = "one\ntwo\nthree"
		let locale = Locale(identifier: "en_US")
		let preview = try await SearchMatchHighlight.prepareText(
			.plain(text),
			query: "",
			locale: locale
		)
		let card = try await SearchMatchHighlight.prepareCard(
			.plain(text),
			query: "",
			locale: locale,
			leadInCharacters: 5,
			characterLimit: 3
		)
		#expect(String(preview.characters) == text)
		#expect(String(card.characters) == "one")
		#expect(card.runs.allSatisfy { $0.backgroundColor == nil })
	}
}
