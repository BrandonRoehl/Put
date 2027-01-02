import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test
	func sourceAppFilterIDPrefersBundleIdentifierAndHasStableNameFallback() {
		let bundled = SourceAppFilterID(
			bundleID: " com.apple.Safari ",
			sourceAppName: "Safari"
		)
		#expect(bundled.bundleIdentifier == "com.apple.Safari")
		#expect(bundled.fallbackDisplayName == nil)
		#expect(bundled.isValid)
		#expect(bundled.rawValue == "com.apple.Safari")

		let fallback = SourceAppFilterID(
			bundleID: nil,
			sourceAppName: " Notes "
		)
		#expect(fallback.bundleIdentifier == nil)
		#expect(fallback.fallbackDisplayName == "Notes")
		#expect(fallback.isValid)
		#expect(fallback == SourceAppFilterID(displayName: "Notes"))
		#expect(fallback != SourceAppFilterID(displayName: "notes"))
		#expect(fallback != SourceAppFilterID(bundleID: "Notes"))

		let emptyBundleFallsBack = SourceAppFilterID(
			bundleID: "  ",
			sourceAppName: "Safari"
		)
		#expect(emptyBundleFallsBack.fallbackDisplayName == "Safari")
		#expect(
			emptyBundleFallsBack
				== SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")
		)

		#expect(
			SourceAppFilterID.resolve(bundleID: nil, sourceAppName: nil) == nil
		)
		#expect(
			SourceAppFilterID.resolve(bundleID: "  ", sourceAppName: " ") == nil
		)
		#expect(
			SourceAppFilterID.resolve(
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari"
			) == bundled
		)
		#expect(
			SourceAppFilterID.resolve(bundleID: "", sourceAppName: "Notes")
				== fallback
		)

		var filters = SearchFilters(activeRegisterBinID: historyID)
		filters.toggleSourceApp(fallback)
		#expect(filters.sourceAppFilterIDs == [fallback])
		filters.toggleSourceApp(fallback)
		#expect(filters.sourceAppFilterIDs.isEmpty)
		filters.setSourceApp(bundled, selected: true)
		#expect(filters.sourceAppFilterIDs == [bundled])
		filters.setSourceApp(bundled, selected: false)
		#expect(filters.sourceAppFilterIDs.isEmpty)
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
	}

	@Test
	func
		sourceAppOptionsDeduplicateFallbacksPreferNamesAndSortDeterministically()
	{
		let options = SearchSourceAppOption.options(from: [
			register(bundleID: "com.apple.Safari", sourceAppName: "Safari"),
			register(bundleID: "com.apple.Safari", sourceAppName: "Safari"),
			register(bundleID: nil, sourceAppName: "Notes"),
			register(bundleID: nil, sourceAppName: "Notes"),
			register(bundleID: "com.example.zeta", sourceAppName: nil),
			register(bundleID: nil, sourceAppName: nil),
		])
		#expect(
			options.map(\.displayName) == [
				"com.example.zeta", "Notes", "Safari",
			]
		)
		#expect(
			options.map(\.id) == [
				SourceAppFilterID(
					bundleID: "com.example.zeta",
					sourceAppName: nil
				),
				SourceAppFilterID(bundleID: nil, sourceAppName: "Notes"),
				SourceAppFilterID(
					bundleID: "com.apple.Safari",
					sourceAppName: "Safari"
				),
			]
		)
		#expect(
			SearchSourceAppOption.options(from: [
				register(bundleID: "com.example.app", sourceAppName: nil),
				register(bundleID: "com.example.app", sourceAppName: "Example"),
			]).map(\.displayName) == ["Example"]
		)
	}
}
