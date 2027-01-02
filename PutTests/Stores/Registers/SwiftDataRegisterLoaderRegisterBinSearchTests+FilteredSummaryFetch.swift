import Foundation
import Testing

@testable import Put

extension SwiftDataRegisterLoaderRegisterBinSearchTests {
	@Test
	func
		filteredSummaryFetchShapeStaysBoundedAndSourceAppsAreLightweightAndDistinct()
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
		let scope = [historyID, boardA.id]
		for index in 0..<12 {
			let boardID = index.isMultiple(of: 2) ? historyID : boardA.id
			let hasBundle = !index.isMultiple(of: 4)
			try store.saveRegister(
				filteredRegister(
					"Needle \(index)",
					kind: index.isMultiple(of: 3) ? .link : .text,
					boardID: boardID,
					bundleID: hasBundle ? "com.apple.Safari" : nil,
					sourceAppName: hasBundle ? "Safari" : "Notes",
					captureTime: index.isMultiple(of: 5) ? nil : today
				)
			)
		}

		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		var filters = SearchFilters(registerBinIDs: Set(scope))
		filters.kinds = [.text, .link]
		filters.sourceAppFilterIDs = [
			SourceAppFilterID(
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari"
			)
		]
		filters.dateFilter = .today

		let first = try await loader.summaries(
			onRegisterBins: scope,
			matching: "needle",
			filters: filters,
			now: now,
			calendar: calendar
		)
		#expect(first.visible.count == 7)
		let summaryFetches = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(summaryFetches.count == 2)
		#expect(
			summaryFetches.allSatisfy { observation in
				let properties = observation.properties ?? []
				return !properties.contains("searchableText")
					&& !properties.contains("snapshotPayload")
					&& !properties.contains("localPayload")
					&& !properties.contains("localMetadataPayload")
					&& properties.contains("id")
					&& properties.contains("entryTime")
					&& properties.contains("registerBinID")
			}
		)
		#expect(
			summaryFetches.first?.properties == [
				"id", "entryTime", "registerBinID",
			]
		)
		#expect(
			summaryFetches.last?.properties == [
				"id", "entryTime", "registerBinID", "kindRawValue",
				"sourceAppBundleID",
				"sourceAppName", "captureTime",
			]
		)

		// Another query with unchanged filters still uses one active + one visible fetch.
		_ = try await loader.summaries(
			onRegisterBins: scope,
			matching: "needle 1",
			filters: filters,
			now: now,
			calendar: calendar
		)
		let afterSecondQuery = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(afterSecondQuery.count == 4)

		let filtersOnly = try await loader.summaries(
			onRegisterBins: scope,
			matching: "",
			filters: filters,
			now: now,
			calendar: calendar,
			cachedActive: first.active
		)
		#expect(filtersOnly == first)
		let filterOnlyFetches = fetches.observations.filter {
			$0.purpose == .summaries(query: "")
		}
		#expect(filterOnlyFetches.count == 1)
		#expect(
			filterOnlyFetches.first?.properties
				== summaryFetches.last?.properties
		)

		// Source app options read only Source app columns once and deduplicate.
		let options = try await loader.sourceApps(onRegisterBins: scope)
		#expect(options.map(\.displayName) == ["Notes", "Safari"])
		let sourceAppFetches = fetches.observations.filter {
			$0.purpose == .sourceApps
		}
		#expect(sourceAppFetches.count == 1)
		#expect(
			sourceAppFetches.first?.properties == [
				"sourceAppBundleID", "sourceAppName",
			]
		)
		#expect(sourceAppFetches.first?.resultCount == 12)

		// Empty scope returns nothing without a storage fetch.
		let beforeEmpty = fetches.observations.count
		#expect(try await loader.sourceApps(onRegisterBins: []).isEmpty)
		#expect(fetches.observations.count == beforeEmpty)
	}
}
