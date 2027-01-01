import Foundation
import Testing

@testable import Put

struct SearchMatchHighlightTests {
    @Test func findsEveryMatchAsCharacterOffsets() {
        let offsets = SearchMatchHighlight.characterOffsets(
            of: "cat",
            in: "Cat cat scatter CAT"
        )
        #expect(offsets == [0..<3, 4..<7, 9..<12, 16..<19])
    }

    @Test func matchOffsetsIgnoreCaseAndDiacritics() {
        let offsets = SearchMatchHighlight.characterOffsets(of: "cafe", in: "Café")
        #expect(offsets == [0..<4])
    }

    @Test func excerptKeepsLeadInAndPrefixesEllipsis() {
        let text = String(repeating: "a", count: 30) + "needle" + "tail"
        let excerpt = SearchMatchHighlight.excerpt(
            text,
            query: "needle",
            leadInCharacters: 5
        )
        #expect(excerpt == "…aaaaaneedletail")
    }

    @Test func excerptReturnsOriginalWhenMatchNearStartOrMissing() {
        #expect(
            SearchMatchHighlight.excerpt(
                "needle-tail",
                query: "needle",
                leadInCharacters: 5
            ) == "needle-tail"
        )
        #expect(
            SearchMatchHighlight.excerpt(
                "no match here",
                query: "needle",
                leadInCharacters: 5
            ) == "no match here"
        )
    }

    @Test func highlightedMarksMatchesAndKeepsText() {
        let attributed = SearchMatchHighlight.highlighted(
            "Hello hello HELLO",
            query: "hello"
        )
        #expect(String(attributed.characters) == "Hello hello HELLO")
        let highlightedRuns = attributed.runs.filter { $0.backgroundColor != nil }
        #expect(highlightedRuns.count == 3)
    }

    @Test func attributedLinesPreserveLineBreaks() {
        let attributed = AttributedString("one\ntwo\nthree")
        let lines = SearchMatchHighlight.attributedLines(attributed)
        #expect(lines.map { String($0.characters) } == ["one", "two", "three"])
    }
}
