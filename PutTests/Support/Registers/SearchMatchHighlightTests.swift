import Foundation
import Testing

@testable import Put

struct SearchMatchHighlightTests {
	@Test func highlightsEachMatchAcrossCaseAndDiacritics() async throws {
		let text = "Café cafe CAFÉ"
		let attributed = try await SearchMatchHighlight.prepareText(
			.plain(text),
			query: "cafe",
			locale: Locale(identifier: "en_US")
		)
		#expect(String(attributed.characters) == text)
		#expect(attributed.runs.filter { $0.backgroundColor != nil }.count == 3)
	}
}
