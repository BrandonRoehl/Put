import Foundation
import Testing

@testable import Put

extension SearchFiltersTests {
	@Test func datePresetsUseLocalCalendarDayBoundaries() {
		let calendar = testCalendar()
		let now = localDate(
			calendar,
			year: 2026,
			month: 3,
			day: 15,
			hour: 15,
			minute: 30
		)
		let todayStart = localDate(calendar, year: 2026, month: 3, day: 15)
		let tomorrowStart = localDate(calendar, year: 2026, month: 3, day: 16)
		let sevenDayStart = localDate(calendar, year: 2026, month: 3, day: 9)
		let thirtyDayStart = localDate(calendar, year: 2026, month: 2, day: 14)

		#expect(
			SearchDateFilter.any.lowerBound(now: now, calendar: calendar) == nil
		)
		#expect(
			SearchDateFilter.any.upperBound(now: now, calendar: calendar) == nil
		)
		#expect(
			SearchDateFilter.any.dateInterval(now: now, calendar: calendar)
				== nil
		)
		#expect(
			SearchDateFilter.any.includes(
				captureTime: nil,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			SearchDateFilter.any.matches(
				captureTime: nil,
				now: now,
				calendar: calendar
			)
		)

		#expect(
			SearchDateFilter.today.lowerBound(now: now, calendar: calendar)
				== todayStart
		)
		#expect(
			SearchDateFilter.today.upperBound(now: now, calendar: calendar)
				== tomorrowStart
		)
		#expect(
			SearchDateFilter.today.includes(
				captureTime: todayStart,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.today.includes(
				captureTime: todayStart.addingTimeInterval(-1),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			SearchDateFilter.today.includes(
				captureTime: tomorrowStart.addingTimeInterval(-1),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.today.includes(
				captureTime: tomorrowStart,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.today.includes(
				captureTime: nil,
				now: now,
				calendar: calendar
			)
		)

		#expect(
			SearchDateFilter.last7Days.lowerBound(now: now, calendar: calendar)
				== sevenDayStart
		)
		#expect(
			SearchDateFilter.last7Days.includes(
				captureTime: sevenDayStart,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.last7Days.includes(
				captureTime: sevenDayStart.addingTimeInterval(-1),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.last7Days.includes(
				captureTime: nil,
				now: now,
				calendar: calendar
			)
		)

		#expect(
			SearchDateFilter.last30Days.lowerBound(now: now, calendar: calendar)
				== thirtyDayStart
		)
		#expect(
			SearchDateFilter.last30Days.includes(
				captureTime: thirtyDayStart,
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.last30Days.includes(
				captureTime: thirtyDayStart.addingTimeInterval(-1),
				now: now,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.last30Days.includes(
				captureTime: nil,
				now: now,
				calendar: calendar
			)
		)

		// A day before DST spring-forward still uses local midnight, not 24h offsets.
		let dstNow = localDate(calendar, year: 2026, month: 3, day: 9, hour: 10)
		let dstSevenDayStart = localDate(calendar, year: 2026, month: 3, day: 3)
		#expect(
			SearchDateFilter.last7Days.lowerBound(
				now: dstNow,
				calendar: calendar
			)
				== dstSevenDayStart
		)
		#expect(
			SearchDateFilter.last7Days.includes(
				captureTime: dstSevenDayStart,
				now: dstNow,
				calendar: calendar
			)
		)
		#expect(
			!SearchDateFilter.last7Days.includes(
				captureTime: dstSevenDayStart.addingTimeInterval(-1),
				now: dstNow,
				calendar: calendar
			)
		)
	}
}
