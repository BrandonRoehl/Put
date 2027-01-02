import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	// MARK: - Kind, Source app, and capture date filters

	@Test func kindSourceAndDateFiltersCombineWithQueryOrderingAndReset()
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
		let todayEarlier = localDate(
			calendar,
			year: 2026,
			month: 3,
			day: 15,
			hour: 0
		)
		let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
		let old = localDate(calendar, year: 2026, month: 3, day: 1, hour: 9)

		let hLink = try saveFiltered(
			"Alpha Safari Link",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: today,
			in: store
		)
		let hText = try saveFiltered(
			"Alpha Text",
			kind: .text,
			boardID: historyID,
			captureTime: todayLater,
			in: store
		)
		let hOld = try saveFiltered(
			"Alpha Old Link",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: old,
			in: store
		)
		let aRecent = try saveFiltered(
			"Alpha A Link",
			kind: .link,
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: recent,
			in: store
		)
		let aImage = try saveFiltered(
			"Alpha A Image",
			kind: .image,
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: todayEarlier,
			in: store
		)

		var committed: [UUID] = []
		let overlay = makeOverlay(
			store: store,
			onCommit: { committed.append($0.id) },
			now: { now },
			calendar: calendar
		)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.searchKindOptions == RegisterKind.allCases)
		#expect(
			overlay.searchDateFilterOptions == [
				.any, .today, .last7Days, .last30Days,
			]
		)
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Safari"])
		#expect(!overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 0)

		await overlay.updateSearchForTesting("alpha")
		#expect(
			overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id]
		)

		// Kind filter alone reloads results and selects/scrolls to the first visible.
		let kindScroll = overlay.scrollToStartToken
		overlay.toggleSearchKind(.link)
		#expect(overlay.isSearchKindSelected(.link))
		#expect(overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 1)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id, hOld.id])
		#expect(overlay.selectedRegisterID == hLink.id)
		#expect(overlay.scrollToStartToken > kindScroll)

		// Source app filter combines with kind and excludes missing Source apps.
		let safariID = try #require(overlay.searchSourceAppOptions.first?.id)
		overlay.toggleSearchSourceApp(safariID)
		#expect(overlay.isSearchSourceAppSelected(safariID))
		#expect(overlay.activeSearchFilterCount == 2)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id, hOld.id])

		// Capture date filter uses the injected local calendar and excludes nil times.
		let dateScroll = overlay.scrollToStartToken
		overlay.setSearchDateFilter(.today)
		#expect(overlay.isSearchDateFilterSelected(.today))
		#expect(overlay.activeSearchFilterCount == 3)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id])
		#expect(overlay.selectedRegisterID == hLink.id)
		#expect(overlay.scrollToStartToken > dateScroll)

		// Expanding RegisterBin scope combines with every other filter and keeps multi-board order.
		overlay.toggleSearchRegisterBin(id: boardA.id)
		#expect(overlay.activeSearchFilterCount == 5)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		let lastSevenScroll = overlay.scrollToStartToken
		overlay.setSearchDateFilter(.last7Days)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.visibleRegisters.map(\.id) == [hLink.id, aRecent.id])
		#expect(overlay.selectedRegisterID == hLink.id)
		#expect(overlay.scrollToStartToken > lastSevenScroll)
		#expect(overlay.searchResultsSpanMultipleRegisterBins)
		#expect(
			overlay.registerBinContext(forRegisterID: hLink.id)?.name
				== "Clipboard History"
		)
		#expect(
			overlay.registerBinContext(forRegisterID: aRecent.id)?.name == "A"
		)
		#expect(overlay.quickPasteBadge(for: 1) == nil)
		overlay.updateModifierFlags([.command])
		#expect(overlay.quickPasteBadge(for: 1) == "⌘1")
		#expect(overlay.quickPasteBadge(for: 2) == "⌘2")
		#expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == aRecent.id)
		#expect(await overlay.quickPasteLazily(slot: 2)?.id == aRecent.id)
		#expect(committed == [aRecent.id])
		overlay.updateModifierFlags([])

		// Query and filters combine; no match uses existing empty state and clears selection.
		await overlay.updateSearchForTesting("missing")
		#expect(overlay.visibleRegisters.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.emptyState == .noSearchResults)

		// Reset restores the active RegisterBin default and clears every other group.
		await overlay.updateSearchForTesting("alpha")
		overlay.resetSearchFilters()
		#expect(overlay.isSearchExpanded)
		#expect(overlay.searchQuery == "alpha")
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: historyID)
		)
		#expect(!overlay.hasActiveSearchFilters)
		#expect(overlay.activeSearchFilterCount == 0)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			overlay.visibleRegisters.map(\.id) == [hText.id, hLink.id, hOld.id]
		)
		#expect(!overlay.searchResultsSpanMultipleRegisterBins)
		#expect(overlay.registerBinContext(forRegisterID: hLink.id) == nil)
		#expect(overlay.selectedRegisterID == hText.id)

		await overlay.selectRegisterBinForTesting(id: boardA.id)
		#expect(overlay.searchQuery.isEmpty)
		#expect(
			overlay.searchFilters
				== SearchFilters(activeRegisterBinID: boardA.id)
		)
		#expect(overlay.visibleRegisters.map(\.id) == [aImage.id, aRecent.id])
	}
}
