import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func inlineChipsAndSuggestionsShareFilterStateWithPopover()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "Alpha Bin",
			color: .blue,
			at: base
		)
		_ = try saveFiltered(
			"History note",
			boardID: historyID,
			bundleID: "com.apple.Notes",
			sourceAppName: "Notes",
			captureTime: base,
			in: store
		)
		_ = try saveFiltered(
			"Safari note",
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: base,
			in: store
		)

		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()

		#expect(overlay.searchFilterChips.isEmpty)
		#expect(
			overlay.searchFilterSuggestions(for: .kind, prefix: "te")
				.map(\.name) == ["Text"]
		)
		#expect(
			overlay.searchFilterSuggestions(for: .kind, prefix: "x").isEmpty
		)
		#expect(
			overlay.searchFilterSuggestions(prefix: "no").map(\.name) == [
				"Notes"
			]
		)
		#expect(
			overlay.searchFilterSuggestions(prefix: "te").map(\.name) == [
				"Text"
			]
		)

		overlay.addSearchFilterValue(.kind(.text))
		#expect(overlay.searchFilterChips.map(\.value) == [.kind(.text)])
		#expect(overlay.searchFilters.kinds == [.text])
		#expect(
			overlay.searchFilterSuggestions(for: .kind, prefix: "te").isEmpty
		)

		#expect(
			overlay.searchFilterSuggestions(prefix: "al").map(\.name) == [
				"Alpha Bin"
			]
		)
		#expect(
			overlay.searchFilterSuggestions(prefix: "alpha").map(\.name)
				== ["Alpha Bin"]
		)

		// Inline Bin filter replaces the implicit active-Bin default.
		overlay.addSearchFilterValue(.bin(boardA.id))
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id])
		#expect(
			overlay.searchFilterChips.filter {
				if case .bin = $0.value { return true }
				return false
			}.map(\.value) == [.bin(boardA.id)]
		)
		#expect(
			overlay.searchFilterSuggestions(prefix: "s").map(\.name) == [
				"Safari"
			]
		)

		let safari = overlay.searchFilterSuggestions(for: .app, prefix: "sa")
		#expect(safari.map(\.name) == ["Safari"])
		#expect(
			overlay.searchFilterSuggestions(for: .app, prefix: "no").isEmpty
		)
		guard case .app(let safariID) = safari[0].value else {
			Issue.record("Expected a Source app suggestion")
			return
		}
		overlay.addSearchFilterValue(.app(safariID))
		#expect(overlay.isSearchSourceAppSelected(safariID))
		#expect(
			overlay.searchFilterChips.contains { $0.value == .app(safariID) }
		)
		#expect(
			overlay.searchFilterSuggestions(for: .app, prefix: "sa").isEmpty
		)

		overlay.removeSearchFilterValue(.kind(.text))
		#expect(overlay.searchFilters.kinds.isEmpty)
		#expect(
			!overlay.searchFilterChips.contains { $0.value == .kind(.text) }
		)

		overlay.removeSearchFilterValue(.bin(boardA.id))
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(
			!overlay.searchFilterChips.contains { $0.value.tokenKind == .bin }
		)

		overlay.removeSearchFilterValue(.app(safariID))
		#expect(overlay.searchFilters.sourceAppFilterIDs.isEmpty)
		#expect(overlay.searchFilterChips.isEmpty)
	}
}
