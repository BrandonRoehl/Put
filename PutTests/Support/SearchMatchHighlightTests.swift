import Foundation
import Testing

@testable import Put

struct SearchMatchHighlightTests {
    @Test func denseUnicodeCardExcerptBoundsFormattedText() async throws {
        let text = String(repeating: "é", count: 8_000)
        let excerpt = try await SearchMatchHighlight.prepareCard(
            .plain(text),
            query: "e",
            locale: Locale(identifier: "en_US"),
            leadInCharacters: 26,
            characterLimit: 128
        )
        #expect(String(excerpt.characters) == String(repeating: "é", count: 128) + "…")
        #expect(excerpt.runs.first?.backgroundColor != nil)
        #expect(text.count == 8_000)
    }

    @Test func latePreviewMatchUsesIndexedLinesAndRetainsTheFullLog() async throws {
        let log = String(repeating: "normal\r\n", count: 100_000) + "Late Café\n"
        let layout = try await RegisterPreviewSearchLayout.prepare([.text(log)])
        #expect(layout.rows.count == 100_002)
        let anchor = try await layout.firstMatchRow(
            query: "cafe",
            locale: Locale(identifier: "en_US")
        )
        #expect(anchor == 99_999)
        guard case .line(let match, _, _) = layout.row(at: 100_000) else {
            Issue.record("Expected the match on its own line")
            return
        }
        #expect(match.string == "Late Café")
        #expect(log.hasSuffix("Late Café\n"))
    }

    @Test func highlightsEachMatchAcrossCaseAndDiacritics() async throws {
        let text = "Café cafe CAFÉ"
        let attributed = try await SearchMatchHighlight.prepareText(
            .plain(text), query: "cafe", locale: Locale(identifier: "en_US")
        )
        #expect(String(attributed.characters) == text)
        #expect(attributed.runs.filter { $0.backgroundColor != nil }.count == 3)
    }

    @Test func lateCardMatchPreservesRichAttributesAndFullSnapshot() async throws {
        let text = String(repeating: "ahead of the match\n", count: 10_000) + "nearby Café tail"
        let snapshot = PasteboardSnapshot.plainText(text)
        var rich = AttributedString(text)
        rich.link = URL(string: "https://example.com")
        let excerpt = try await SearchMatchHighlight.prepareCard(
            .rich(rich), query: "cafe", locale: Locale(identifier: "en_US"),
            leadInCharacters: 7, characterLimit: 40
        )
        #expect(String(excerpt.characters) == "…nearby Café tail")
        #expect(excerpt.runs.first { $0.backgroundColor != nil }?.link == rich.link)
        #expect(snapshot.plainTextProjection == text)
        #expect(String(rich.characters) == text)
    }

    @Test func emptyQueryKeepsPlainPreviewAndBoundsCardWithoutHighlights() async throws {
        let text = "one\ntwo\nthree"
        let locale = Locale(identifier: "en_US")
        let preview = try await SearchMatchHighlight.prepareText(.plain(text), query: "", locale: locale)
        let card = try await SearchMatchHighlight.prepareCard(
            .plain(text), query: "", locale: locale, leadInCharacters: 5, characterLimit: 3
        )
        #expect(String(preview.characters) == text)
        #expect(String(card.characters) == "one")
        #expect(card.runs.allSatisfy { $0.backgroundColor == nil })
    }

    @MainActor
    @Test func obsoletePreparationCannotPublishAfterQueryReplacement() async {
        let revision = UUID()
        let locale = Locale(identifier: "en_US")
        let old = SearchHighlightRequest(revision: revision, query: "old", locale: locale)
        let latest = SearchHighlightRequest(revision: revision, query: "new", locale: locale)
        let gate = RegisterLoadGate()
        let preparation = SearchHighlightPreparation<String>()
        let suspended = Task {
            await preparation.prepare(old) {
                await gate.hold()
                return "old result"
            }
        }
        await gate.waitUntilHeld()
        await preparation.prepare(latest) { "new result" }
        suspended.cancel()
        await gate.release()
        await suspended.value

        #expect(preparation.result?.request == latest)
        #expect(preparation.result?.value == "new result")
        preparation.invalidate()
        #expect(preparation.result == nil)
    }
}
