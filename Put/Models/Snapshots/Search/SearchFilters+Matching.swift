import Foundation

nonisolated extension SearchFilters {
	/// Applies the non-query filter groups to a Register's lightweight fields.
	/// Empty groups are inert; missing Source app/capture time are excluded only
	/// when the corresponding filter group is active.
	func matches(
		kind: RegisterKind,
		sourceAppBundleID: String?,
		sourceAppName: String?,
		captureTime: Date?,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		if !kinds.isEmpty, !kinds.contains(kind) {
			return false
		}
		if !sourceAppFilterIDs.isEmpty {
			guard
				let sourceAppID = SourceAppFilterID.resolve(
					bundleID: sourceAppBundleID,
					sourceAppName: sourceAppName
				),
				sourceAppFilterIDs.contains(sourceAppID)
			else {
				return false
			}
		}
		if !dateFilter.includes(
			captureTime: captureTime,
			now: now,
			calendar: calendar
		) {
			return false
		}
		return true
	}

	/// Applies all filter groups to a Register snapshot.
	func matches(
		_ register: RegisterSnapshot,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		matches(
			kind: register.kind,
			sourceAppBundleID: register.sourceAppBundleID,
			sourceAppName: register.sourceAppName,
			captureTime: register.captureTime,
			now: now,
			calendar: calendar
		)
	}

	/// Search predicate combining the canonical query match with all active
	/// filter groups. An empty query matches any text while still applying filters.
	func matches(
		_ register: RegisterSnapshot,
		query: String,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		return register.matchesSearch(query)
			&& matches(register, now: now, calendar: calendar)
	}
}
