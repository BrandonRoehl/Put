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
        guard case .line(let match, _, _, _) = layout.row(at: 100_000) else {
            Issue.record("Expected the match on its own line")
            return
        }
        #expect(match.string == "Late Café")
        #expect(log.hasSuffix("Late Café\n"))
    }

    @Test func denseNewlinesRetainSparseNavigationCheckpoints() async throws {
        let layout = try await RegisterPreviewSearchLayout.prepare([
            .text(String(repeating: "\n", count: 250_000) + "last line")
        ])

        #expect(layout.rows.count == 250_001)
        #expect(layout.retainedCheckpointCount < 2_000)
        let anchor = try await layout.firstMatchRow(query: "last line", locale: .current)
        #expect(anchor == 249_999)
        guard case .line(let last, _, _, _) = layout.row(at: 250_000) else {
            Issue.record("Expected the last line to remain accessible")
            return
        }
        #expect(last.string == "last line")
    }

    @Test func lateMatchWithinOneWrappedLineHasItsOwnRichTextRow() async throws {
        let plain = String(repeating: "é", count: 4_000) + " target"
        var rich = AttributedString(plain)
        rich.link = URL(string: "https://example.com")
        let layout = try await RegisterPreviewSearchLayout.prepare([
            .richText(rich, plainText: plain)
        ])

        let target = try #require(await layout.firstMatchRow(query: "target", locale: .current))
        #expect(target > 0)
        var reconstructed = ""
        for row in layout.rows {
            guard case .line(.rich(let text), _, _, _) = layout.row(at: row) else {
                Issue.record("Expected a rich-text slice")
                return
            }
            let characters = String(text.characters)
            #expect(characters.count <= 200)
            #expect(text.link == rich.link)
            if row == target { #expect(characters.hasSuffix(" target")) }
            reconstructed += characters
        }
        #expect(reconstructed == plain)
    }

    @Test func searchHighlightsBothSidesOfAWrappedPreviewMatch() async throws {
        let text = String(repeating: "x", count: 157) + "Café noir"
        let layout = try await RegisterPreviewSearchLayout.prepare([.text(text)])
        var highlightedText = ""
        for index in layout.rows {
            guard case .line(let slice, _, _, let context) = layout.row(at: index) else {
                Issue.record("Expected a preview text slice")
                return
            }
            let highlighted = try await SearchMatchHighlight.prepareText(
                slice, query: "CAFE NOIR", locale: .current, context: context
            )
            for run in highlighted.runs where run.backgroundColor != nil {
                highlightedText += String(highlighted[run.range].characters)
            }
        }
        #expect(highlightedText == "Café noir")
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
