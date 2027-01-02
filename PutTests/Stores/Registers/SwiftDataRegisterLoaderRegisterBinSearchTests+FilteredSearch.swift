import Foundation
import Testing

@testable import Put

extension SwiftDataRegisterLoaderRegisterBinSearchTests {
	@Test
	func
		filteredSearchCombinesGroupsHonorsMissingFieldsAndKeepsOrderingAndScope()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .green,
			at: base
		)
		let calendar = filterCalendar()
		let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
		let todayStart = localDate(calendar, year: 2026, month: 3, day: 15)
		let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
		let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
		let old = localDate(calendar, year: 2026, month: 3, day: 1, hour: 9)
		let justBeforeToday = todayStart.addingTimeInterval(-1)

		let hLinkToday = filteredRegister(
			"Needle History Link Today",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: today
		)
		let hTextToday = filteredRegister(
			"Needle History Text Today",
			kind: .text,
			boardID: historyID,
			captureTime: localDate(
				calendar,
				year: 2026,
				month: 3,
				day: 15,
				hour: 10
			)
		)
		let hLinkOld = filteredRegister(
			"Needle History Link Old",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: old
		)
		let hBoundaryBefore = filteredRegister(
			"Needle History Boundary Before",
			kind: .link,
			boardID: historyID,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: justBeforeToday
		)
		let aLinkRecent = filteredRegister(
			"Needle A Link Recent",
			kind: .link,
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: recent
		)
		let aImageToday = filteredRegister(
			"Needle A Image Today",
			kind: .image,
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: todayStart
		)
		let bLinkFallback = filteredRegister(
			"Needle B Link Fallback",
			kind: .link,
			boardID: boardB.id,
			sourceAppName: "Safari",
			captureTime: today
		)
		let bMissingSource = filteredRegister(
			"Needle B Missing Source",
			kind: .link,
			boardID: boardB.id,
			captureTime: today
		)
		let bMissingCapture = filteredRegister(
			"Needle B Missing Capture",
			kind: .link,
			boardID: boardB.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari"
		)
		let bOutOfScope = filteredRegister(
			"Needle B Other",
			kind: .text,
			boardID: boardB.id,
			captureTime: today
		)
		for register in [
			hLinkToday, hTextToday, hLinkOld, hBoundaryBefore, aLinkRecent,
			aImageToday, bLinkFallback, bMissingSource, bMissingCapture,
			bOutOfScope,
		] {
			try store.saveRegister(register)
		}

		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)

		// Default filters preserve single-RegisterBin newest-entered order and scope.
		var filters = SearchFilters(registerBinIDs: [historyID])
		let unfiltered = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(
			unfiltered.visible.map(\.id) == [
				hTextToday.id, hLinkToday.id, hBoundaryBefore.id, hLinkOld.id,
			]
		)
		#expect(unfiltered.active.count == 4)

		// Kind filter alone (multi-select) excludes other kinds.
		filters.kinds = [.link]
		let linksOnly = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(
			linksOnly.visible.map(\.id) == [
				hLinkToday.id, hBoundaryBefore.id, hLinkOld.id,
			]
		)

		// Source app filter matches bundle ID and excludes missing Source apps.
		filters.kinds = []
		filters.sourceAppFilterIDs = [
			SourceAppFilterID(
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari"
			)
		]
		let bundleSource = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(
			bundleSource.visible.map(\.id) == [
				hLinkToday.id, hBoundaryBefore.id, hLinkOld.id,
			]
		)

		// Fallback Source app ID matches only registers without a bundle ID.
		filters.sourceAppFilterIDs = [
			SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")
		]
		let fallbackSource = try await loader.summaries(
			onRegisterBins: [historyID, boardA.id, boardB.id],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(fallbackSource.visible.map(\.id) == [bLinkFallback.id])

		// Date presets use local calendar midnight boundaries and exclude missing times.
		filters.sourceAppFilterIDs = []
		filters.dateFilter = .today
		let todayOnly = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(todayOnly.visible.map(\.id) == [hTextToday.id, hLinkToday.id])

		filters.dateFilter = .last7Days
		let lastSeven = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(
			lastSeven.visible.map(\.id) == [
				hTextToday.id, hLinkToday.id, hBoundaryBefore.id,
			]
		)

		// Multiple filter groups combine with query and selected RegisterBin scope only.
		filters.kinds = [.link]
		filters.sourceAppFilterIDs = [
			SourceAppFilterID(
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari"
			)
		]
		filters.dateFilter = .last7Days
		let combinedScope = [historyID, boardA.id]
		let combined = try await loader.summaries(
			onRegisterBins: combinedScope,
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		// Multi-RegisterBin order: entryTime descending, then RegisterBin order, then ID.
		#expect(
			combined.visible.map(\.id) == [
				hLinkToday.id, hBoundaryBefore.id, aLinkRecent.id,
			]
		)
		#expect(!combined.visible.contains { $0.id == bLinkFallback.id })
		#expect(!combined.visible.contains { $0.id == bMissingSource.id })
		#expect(!combined.visible.contains { $0.id == bMissingCapture.id })
		#expect(!combined.visible.contains { $0.id == bOutOfScope.id })

		// An empty query removes the text constraint and keeps every field filter.
		let noMatch = try await loader.summaries(
			onRegisterBins: combinedScope,
			matching: "not-present",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(noMatch.visible.isEmpty)
		let emptyQuery = try await loader.summaries(
			onRegisterBins: combinedScope,
			matching: "",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(emptyQuery.active.count == 6)
		#expect(emptyQuery.visible == combined.visible)

		// Both midnight boundaries are correct in storage-driven search too.
		var boundaryFilters = SearchFilters(registerBinIDs: [historyID])
		boundaryFilters.dateFilter = .today
		let boundary = try await loader.summaries(
			onRegisterBins: [historyID],
			matching: "needle",
			filters: boundaryFilters,
			now: now,
			calendar: calendar
		)
		#expect(boundary.visible.map(\.id) == [hTextToday.id, hLinkToday.id])
		#expect(!boundary.visible.contains { $0.id == hBoundaryBefore.id })
	}
}
