import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test func defaultFiltersHaveEmptyOptionalGroupsAndResetClearsEveryGroup() {
		var filters = SearchFilters(activeRegisterBinID: historyID)
		#expect(filters.kinds.isEmpty)
		#expect(filters.sourceAppFilterIDs.isEmpty)
		#expect(filters.dateFilter == .any)
		#expect(filters.isDefault(activeRegisterBinID: historyID))
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
		#expect(!filters.hasKindFilters)
		#expect(!filters.hasSourceAppFilters)
		#expect(!filters.hasDateFilter)
		#expect(!filters.hasAdditionalFilters)

		let other = UUID()
		let source = SourceAppFilterID(
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari"
		)
		filters.setRegisterBin(other, selected: true)
		filters.setKind(.link, selected: true)
		filters.setSourceApp(source, selected: true)
		filters.setDateFilter(.last7Days)
		#expect(!filters.isDefault(activeRegisterBinID: historyID))
		#expect(filters.hasAdditionalFilters)
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 5)

		filters.reset(activeRegisterBinID: historyID)
		#expect(filters == SearchFilters(activeRegisterBinID: historyID))
		#expect(filters.kinds.isEmpty)
		#expect(filters.sourceAppFilterIDs.isEmpty)
		#expect(filters.dateFilter == .any)
		#expect(filters.isDefault(activeRegisterBinID: historyID))
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
	}

	@Test func kindsSupportMultiSelectAndEmptyMeansAllKinds() {
		var filters = SearchFilters(activeRegisterBinID: historyID)
		filters.toggleKind(.link)
		filters.toggleKind(.image)
		#expect(filters.kinds == [.link, .image])
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 2)

		filters.setKind(.link, selected: false)
		#expect(filters.kinds == [.image])
		filters.toggleKind(.image)
		#expect(filters.kinds.isEmpty)
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)

		filters.setKind(.richText, selected: true)
		filters.setKind(.files, selected: true)
		#expect(filters.kinds == [.richText, .files])
		#expect(
			Set(RegisterKind.allCases) == [
				.text, .richText, .link, .image, .files,
			]
		)
	}

	@Test func activeFilterCountCountsEverySelectedValueAcrossAllGroups() {
		var filters = SearchFilters(activeRegisterBinID: historyID)
		let boardB = UUID()
		let boardC = UUID()
		let safari = SourceAppFilterID(bundleID: "com.apple.Safari")
		let notes = SourceAppFilterID(displayName: "Notes")
		filters.setRegisterBin(boardB, selected: true)
		filters.setRegisterBin(boardC, selected: true)
		filters.setKind(.link, selected: true)
		filters.setKind(.image, selected: true)
		filters.setSourceApp(safari, selected: true)
		filters.setSourceApp(notes, selected: true)
		filters.setDateFilter(.today)
		#expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 8)
	}

	@Test
	func sourceAppFilterMatchesBundleOrFallbackAndExcludesMissingSourceApp() {
		let safariBundle = SourceAppFilterID(
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari"
		)
		let safariFallback = SourceAppFilterID(
			bundleID: nil,
			sourceAppName: "Safari"
		)

		var filters = SearchFilters(activeRegisterBinID: historyID)
		filters.setSourceApp(safariBundle, selected: true)
		let bundled = register(
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari"
		)
		let fallbackOnly = register(bundleID: nil, sourceAppName: "Safari")
		let missing = register(bundleID: nil, sourceAppName: nil)
		let other = register(
			bundleID: "com.apple.Notes",
			sourceAppName: "Notes"
		)

		#expect(filters.matches(bundled))
		#expect(!filters.matches(fallbackOnly))
		#expect(!filters.matches(missing))
		#expect(!filters.matches(other))

		// Empty Source app group is inert and includes registers without one.
		let noSourceFilter = SearchFilters(activeRegisterBinID: historyID)
		#expect(noSourceFilter.matches(bundled))
		#expect(noSourceFilter.matches(fallbackOnly))
		#expect(noSourceFilter.matches(missing))

		filters.setSourceApp(safariBundle, selected: false)
		filters.setSourceApp(safariFallback, selected: true)
		#expect(filters.matches(fallbackOnly))
		#expect(!filters.matches(bundled))
		#expect(
			filters.matches(register(bundleID: "", sourceAppName: "Safari"))
		)
		#expect(
			!filters.matches(register(bundleID: nil, sourceAppName: " safari "))
		)
		#expect(!filters.matches(missing))
		#expect(missing.sourceAppFilterID == nil)
		#expect(bundled.sourceAppFilterID == safariBundle)
		#expect(fallbackOnly.sourceAppFilterID == safariFallback)
	}
}
