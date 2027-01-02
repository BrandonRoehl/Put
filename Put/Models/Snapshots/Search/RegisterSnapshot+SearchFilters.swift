import Foundation

nonisolated extension RegisterSnapshot {
	var sourceAppFilterID: SourceAppFilterID? {
		SourceAppFilterID.resolve(
			bundleID: sourceAppBundleID,
			sourceAppName: sourceAppName
		)
	}

	/// Search predicate combining query matching with all filter groups.
	/// An empty query applies only the active filter groups.
	func matchesSearch(
		_ query: String,
		filters: SearchFilters,
		now: Date = Date(),
		calendar: Calendar = .current
	) -> Bool {
		filters.matches(self, query: query, now: now, calendar: calendar)
	}
}
