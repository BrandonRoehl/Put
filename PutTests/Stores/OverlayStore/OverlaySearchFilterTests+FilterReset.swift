import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test func newFilterGroupsResetOnCollapseEscapeBoardSwitchAndDismiss()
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
		let history = try saveFiltered(
			"Alpha History",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: today,
			in: store
		)
		let a = try saveFiltered(
			"Alpha A",
			kind: .link,
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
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
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		let safariID = try #require(overlay.searchSourceAppOptions.first?.id)
		await overlay.updateSearchForTesting("alpha")
		overlay.toggleSearchKind(.link)
		overlay.toggleSearchSourceApp(safariID)
		overlay.setSearchDateFilter(.today)
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeSearchFilterCount == 5)

		overlay.collapseSearch()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(overlay.searchSourceAppOptions.isEmpty)
		#expect(overlay.activeSearchFilterCount == 0)
		#expect(overlay.searchQuery.isEmpty)
		#expect(overlay.visibleRegisters.map(\.id) == [history.id])

		// Expanding resets/initializes all groups to the active RegisterBin default.
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
		await overlay.updateSearchForTesting("alpha")
		overlay.toggleSearchKind(.link)
		overlay.toggleSearchSourceApp(safariID)
		overlay.setSearchDateFilter(.today)
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [history.id, a.id])

		// Switching active RegisterBin resets query and every filter group.
		await overlay.selectRegisterBinForTesting(id: boardA.id)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
		#expect(overlay.visibleRegisters.map(\.id) == [a.id])

		// Escape collapses and resets.
		await overlay.updateSearchForTesting("alpha")
		overlay.toggleSearchKind(.link)
		overlay.setSearchDateFilter(.last7Days)
		await overlay.loadVisibleRegistersForTesting()
		let controller = makeController(store: overlay)
		controller.handleEscape()
		await overlay.waitForPendingSummaryLoad()
		#expect(!overlay.isSearchExpanded)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.searchSourceAppOptions.isEmpty)

		// Dismissing resets and reopening starts from defaults.
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		await overlay.updateSearchForTesting("alpha")
		overlay.toggleSearchKind(.image)
		overlay.setSearchDateFilter(.last30Days)
		overlay.markDismissed()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.searchSourceAppOptions.isEmpty)
		#expect(!overlay.isSearchExpanded)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
	}
}
