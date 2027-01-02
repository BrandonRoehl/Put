import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test
	func allFilterGroupsCombineWithQueryAndRespectMissingFieldsAndEmptyGroups()
	{
		let calendar = testCalendar()
		let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
		let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
		let old = localDate(calendar, year: 2026, month: 2, day: 1, hour: 9)
		let safari = SourceAppFilterID(
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari"
		)

		var filters = SearchFilters(activeRegisterBinID: historyID)
		filters.kinds = [.link]
		filters.sourceAppFilterIDs = [safari]
		filters.dateFilter = .today

		let matching = register(
			kind: .link,
			text: "Café Link",
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: today
		)
		#expect(filters.matches(matching, now: now, calendar: calendar))
		#expect(
			filters.matches(
				matching,
				query: "CAFE",
				now: now,
				calendar: calendar
			)
		)
		#expect(
			matching.matchesSearch(
				"cafe\u{301}",
				filters: filters,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!filters.matches(
				matching,
				query: "missing",
				now: now,
				calendar: calendar
			)
		)

		// Wrong kind.
		#expect(
			!filters.matches(
				register(
					kind: .image,
					text: "Café Link",
					bundleID: "com.apple.Safari",
					sourceAppName: "Safari",
					captureTime: today
				),
				now: now,
				calendar: calendar
			)
		)
		// Wrong or missing Source app.
		#expect(
			!filters.matches(
				register(
					kind: .link,
					text: "Café Link",
					bundleID: "com.apple.Notes",
					sourceAppName: "Notes",
					captureTime: today
				),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!filters.matches(
				register(
					kind: .link,
					text: "Café Link",
					captureTime: today
				),
				now: now,
				calendar: calendar
			)
		)
		// Wrong or missing capture time.
		#expect(
			!filters.matches(
				register(
					kind: .link,
					text: "Café Link",
					bundleID: "com.apple.Safari",
					sourceAppName: "Safari",
					captureTime: old
				),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!filters.matches(
				register(
					kind: .link,
					text: "Café Link",
					bundleID: "com.apple.Safari",
					sourceAppName: "Safari",
					captureTime: nil
				),
				now: now,
				calendar: calendar
			)
		)

		// Empty query still applies the active filter groups.
		#expect(
			filters.matches(matching, query: "", now: now, calendar: calendar)
		)
		#expect(
			!filters.matches(
				register(kind: .image, text: "anything", captureTime: nil),
				query: "",
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!register(kind: .image, text: "anything", captureTime: nil)
				.matchesSearch(
					"",
					filters: filters,
					now: now,
					calendar: calendar
				)
		)

		// Empty groups are inert.
		let empty = SearchFilters(activeRegisterBinID: historyID)
		#expect(
			empty.matches(
				register(kind: .image, text: nil, captureTime: nil),
				query: "anything",
				now: now,
				calendar: calendar
			) == false
		)
		#expect(
			empty.matches(
				register(kind: .image, text: "anything", captureTime: nil),
				query: "anything",
				now: now,
				calendar: calendar
			)
		)
	}
}
