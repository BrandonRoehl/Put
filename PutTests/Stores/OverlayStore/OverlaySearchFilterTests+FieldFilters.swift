import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func fieldFiltersApplyWithoutTextAndExitRestoresUnfilteredSelection()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let calendar = filterCalendar()
		let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
		let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
		let todayLater = localDate(
			calendar,
			year: 2026,
			month: 3,
			day: 15,
			hour: 10
		)
		let hText = try saveFiltered(
			"Alpha",
			kind: .text,
			boardID: historyID,
			sourceAppName: "Notes",
			captureTime: todayLater,
			in: store
		)
		let hLink = try saveFiltered(
			"Beta",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: today,
			in: store
		)
		let hOld = try saveFiltered(
			"Gamma",
			kind: .text,
			boardID: historyID,
			sourceAppName: "Notes",
			captureTime: localDate(
				calendar,
				year: 2026,
				month: 2,
				day: 1,
				hour: 9
			),
			in: store
		)
		let a = try saveFiltered(
			"Alpha A",
			kind: .link,
			boardID: boardA.id,
			sourceAppName: "Safari",
			captureTime: today,
			in: store
		)

		let overlay = makeOverlay(
			store: store,
			now: { now },
			calendar: calendar
		)
		await overlay.presentForTesting()
		overlay.selectNext()
		#expect(overlay.selectedRegisterID == hLink.id)
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)

		let safari = try #require(
			overlay.searchSourceAppOptions.first { $0.displayName == "Safari" }
		)
		let scrollBefore = overlay.scrollToStartToken
		overlay.toggleSearchSourceApp(safari.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id])
		#expect(overlay.scrollToStartToken > scrollBefore)

		overlay.toggleSearchSourceApp(safari.id)
		overlay.setSearchDateFilter(.today)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id])

		overlay.toggleSearchKind(.link)
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 4)
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id, a.id])
		#expect(overlay.selectedRegisterID == hLink.id)
		#expect(overlay.searchResultsSpanMultipleRegisterBins)

		await overlay.updateSearchForTesting("alpha")
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])

		await overlay.updateSearchForTesting("")
		#expect(overlay.isSearchExpanded)
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id, a.id])

		overlay.toggleSearchKind(.link)
		overlay.toggleSearchKind(.image)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.isEmpty)
		#expect(overlay.emptyState == .noSearchResults)
		#expect(overlay.selectedRegisterID == nil)

		overlay.collapseSearch()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id]
		)
		#expect(overlay.selectedRegisterID == hLink.id)
	}
}
