import Foundation
import Testing

@testable import Put

extension SearchMatchHighlightTests {
	@MainActor
	@Test func obsoletePreparationCannotPublishAfterQueryReplacement() async {
		let revision = UUID()
		let locale = Locale(identifier: "en_US")
		let old = SearchHighlightRequest(
			revision: revision,
			query: "old",
			locale: locale
		)
		let latest = SearchHighlightRequest(
			revision: revision,
			query: "new",
			locale: locale
		)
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
