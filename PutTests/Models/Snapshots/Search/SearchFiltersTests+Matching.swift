import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test func pureSearchMatchingKeepsCaseDiacriticAndEmptyQueryRules() {
		let text = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: "Café Notes",
			sourceAppName: "Safari",
			isSyncEligible: true
		)
		#expect(text.matchesSearch(""))
		#expect(text.matchesSearch("CAFE"))
		#expect(text.matchesSearch("cafe\u{301}"))
		#expect(text.matchesSearch("notes"))
		#expect(text.matchesSearch("safari"))
		#expect(!text.matchesSearch("missing"))

		let image = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .image,
			text: nil,
			isSyncEligible: false
		)
		#expect(image.matchesSearch(""))
		#expect(!image.matchesSearch("anything"))
	}

	@Test func sourceAppAndDateFiltersCombineIndependently() {
		let calendar = testCalendar()
		let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
		let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
		let old = localDate(calendar, year: 2026, month: 2, day: 1, hour: 9)
		let fallback = SourceAppFilterID(bundleID: nil, sourceAppName: "Notes")

		var dateOnly = SearchFilters(activeRegisterBinID: historyID)
		dateOnly.dateFilter = .last7Days
		#expect(
			dateOnly.matches(
				register(captureTime: recent),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!dateOnly.matches(
				register(captureTime: old),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!dateOnly.matches(
				register(captureTime: nil),
				now: now,
				calendar: calendar
			)
		)

		var sourceOnly = SearchFilters(activeRegisterBinID: historyID)
		sourceOnly.sourceAppFilterIDs = [fallback]
		#expect(
			sourceOnly.matches(
				register(sourceAppName: "Notes", captureTime: old),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			sourceOnly.matches(
				register(sourceAppName: "Notes", captureTime: nil),
				now: now,
				calendar: calendar
			)
		)

		var combined = sourceOnly
		combined.dateFilter = .last7Days
		#expect(
			combined.matches(
				register(sourceAppName: "Notes", captureTime: recent),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!combined.matches(
				register(sourceAppName: "Notes", captureTime: old),
				now: now,
				calendar: calendar
			)
		)
	}
}
