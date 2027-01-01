import Foundation
import Testing

@testable import Put

struct SearchFilterTokenTests {
    @Test func parsesTrailingTokenAtStartAndAfterWhitespace() throws {
        let start = try #require(SearchFilterTokenParser.trailingToken(in: "app:sl"))
        #expect(start.kind == .app)
        #expect(start.value == "sl")

        let text = "hello kind:Rich"
        let afterSpace = try #require(
            SearchFilterTokenParser.trailingToken(in: text)
        )
        #expect(afterSpace.kind == .kind)
        #expect(afterSpace.value == "Rich")
        let tokenStart = text.index(text.startIndex, offsetBy: afterSpace.startOffset)
        let tokenEnd = text.index(text.startIndex, offsetBy: afterSpace.endOffset)
        #expect(String(text[tokenStart..<tokenEnd]) == "kind:Rich")

        let emptyValue = try #require(
            SearchFilterTokenParser.trailingToken(in: "bin:")
        )
        #expect(emptyValue.kind == .bin)
        #expect(emptyValue.value == "")
    }

    @Test func ignoresNonTokensAndWhitespaceTail() {
        #expect(SearchFilterTokenParser.trailingToken(in: "") == nil)
        #expect(SearchFilterTokenParser.trailingToken(in: "app:sl ") == nil)
        #expect(SearchFilterTokenParser.trailingToken(in: "apple:sl") == nil)
        #expect(SearchFilterTokenParser.trailingToken(in: "xapp:sl") == nil)
        #expect(SearchFilterTokenParser.trailingToken(in: "plain text") == nil)
    }

    @Test func prefixIsCaseInsensitive() throws {
        let token = try #require(
            SearchFilterTokenParser.trailingToken(in: "App:Slack")
        )
        #expect(token.kind == .app)
        #expect(token.value == "Slack")
    }

    @Test func queryTextExcludesActiveTokenAndTrimsTail() throws {
        let text = "hello app:sl"
        let token = try #require(
            SearchFilterTokenParser.trailingToken(in: text)
        )
        #expect(
            SearchFilterTokenParser.queryText(in: text, activeToken: token) == "hello"
        )
        #expect(
            SearchFilterTokenParser.queryText(in: text, activeToken: nil)
                == "hello app:sl"
        )
        let onlyToken = try #require(
            SearchFilterTokenParser.trailingToken(in: "app:sl")
        )
        #expect(
            SearchFilterTokenParser.queryText(in: "app:sl", activeToken: onlyToken) == ""
        )
    }

    @Test func removingTokenLeavesTrimmedPlainText() throws {
        let text = "hello app:sl"
        let token = try #require(
            SearchFilterTokenParser.trailingToken(in: text)
        )
        #expect(
            SearchFilterTokenParser.removingToken(token, from: text) == "hello"
        )
    }

    @Test func namePrefixMatchingIsCaseAndDiacriticInsensitive() {
        #expect(SearchFilterTokenParser.nameMatches(name: "Safari", prefix: "sa"))
        #expect(SearchFilterTokenParser.nameMatches(name: "café", prefix: "CAFE"))
        #expect(!SearchFilterTokenParser.nameMatches(name: "Safari", prefix: "fari"))
        #expect(SearchFilterTokenParser.nameMatches(name: "Safari", prefix: ""))
    }
    @Test func parsesTrailingPlainWordOnlyWhenNoExplicitToken() throws {
        let candidate = try #require(
            SearchFilterTokenParser.trailingPlainWord(in: "hello Bin Name")
        )
        #expect(candidate.value == "Name")
        let slack = try #require(
            SearchFilterTokenParser.trailingPlainWord(in: "slack")
        )
        #expect(slack.value == "slack")
        #expect(SearchFilterTokenParser.trailingPlainWord(in: "slack ") == nil)
        #expect(SearchFilterTokenParser.trailingPlainWord(in: "app:sl") == nil)
        #expect(SearchFilterTokenParser.trailingPlainWord(in: "") == nil)

        let sentence = "hello slack"
        let sentenceWord = try #require(
            SearchFilterTokenParser.trailingPlainWord(in: sentence)
        )
        let removed = SearchFilterTokenParser.removingPlainWord(
            sentenceWord,
            from: sentence
        )
        #expect(removed == "hello")
        #expect(
            SearchFilterTokenParser.removingPlainWord(slack, from: "slack") == ""
        )
    }
}
