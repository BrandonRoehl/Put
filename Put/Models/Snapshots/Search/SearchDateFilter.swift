import Foundation

/// Capture-date preset for Search.
///
/// Presets use the supplied calendar's local day boundaries. A missing capture
/// time matches only `.any`.
nonisolated enum SearchDateFilter: String, CaseIterable, Equatable, Hashable,
	Sendable
{
	case any
	case today
	case last7Days
	case last30Days

	var displayName: String {
		switch self {
		case .any:
			"Any Time"
		case .today:
			"Today"
		case .last7Days:
			"Last 7 Days"
		case .last30Days:
			"Last 30 Days"
		}
	}

	var isAny: Bool {
		self == .any
	}

	/// Inclusive lower bound of the local calendar-day window, or nil for `.any`.
	func lowerBound(now: Date = Date(), calendar: Calendar = .current) -> Date?
	{
		guard self != .any else { return nil }
		let today = calendar.startOfDay(for: now)
		switch self {
		case .any:
			return nil
		case .today:
			return today
		case .last7Days:
			return calendar.date(byAdding: .day, value: -6, to: today) ?? today
		case .last30Days:
			return calendar.date(byAdding: .day, value: -29, to: today) ?? today
		}
	}

	/// Exclusive upper bound of the local calendar-day window, or nil for `.any`.
	func upperBound(now: Date = Date(), calendar: Calendar = .current) -> Date?
	{
		guard self != .any else { return nil }
		let today = calendar.startOfDay(for: now)
		return calendar.date(byAdding: .day, value: 1, to: today)
			?? today.addingTimeInterval(86_400)
	}

	/// Local calendar-day interval for this preset, or nil for `.any`.
	func dateInterval(
		now: Date = Date(),
		calendar: Calendar = .current
	) -> DateInterval? {
		guard let lower = lowerBound(now: now, calendar: calendar),
			let upper = upperBound(now: now, calendar: calendar)
		else {
			return nil
		}
		return DateInterval(start: lower, end: upper)
	}

	func includes(
		captureTime: Date?,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		guard self != .any else { return true }
		guard let captureTime,
			let lower = lowerBound(now: now, calendar: calendar),
			let upper = upperBound(now: now, calendar: calendar)
		else {
			return false
		}
		return captureTime >= lower && captureTime < upper
	}

	func matches(
		captureTime: Date?,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		includes(captureTime: captureTime, now: now, calendar: calendar)
	}
}
