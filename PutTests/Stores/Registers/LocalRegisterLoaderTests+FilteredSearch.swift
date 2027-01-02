import Foundation
import Testing

@testable import Put

extension LocalRegisterLoaderTests {
	@Test func localAdapterMatchesProductionFilteredSearchAndSourceApps()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .red,
			at: base
		)
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
		calendar.locale = Locale(identifier: "en_US_POSIX")
		let now = calendar.date(
			from: DateComponents(year: 2026, month: 3, day: 15, hour: 15)
		)!
		let today = calendar.date(
			from: DateComponents(year: 2026, month: 3, day: 15, hour: 9)
		)!
		let old = calendar.date(
			from: DateComponents(year: 2026, month: 2, day: 1, hour: 9)
		)!
		let fixtures: [RegisterSnapshot] = [
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .link,
				text: "Café Link",
				sourceAppBundleID: "com.apple.Safari",
				sourceAppName: "Safari",
				isSyncEligible: true,
				captureTime: today,
				entryTime: today,
				updatedAt: today
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .text,
				text: "Café Text",
				sourceAppName: "Notes",
				isSyncEligible: true,
				captureTime: old,
				entryTime: old,
				updatedAt: old
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: boardA.id,
				kind: .link,
				text: "Café A Link",
				sourceAppName: "Safari",
				isSyncEligible: true,
				captureTime: today,
				entryTime: today,
				updatedAt: today
			),
			RegisterSnapshot(
				id: UUID(),
				registerBinID: boardA.id,
				kind: .image,
				text: "Café A Image",
				isSyncEligible: false,
				captureTime: nil,
				entryTime: nil,
				updatedAt: nil
			),
		]
		for fixture in fixtures {
			try save(fixture, in: store)
		}
		let snapshots = try store.registers()
		let production = SwiftDataRegisterLoader(container: store.container)
		let local = LocalRegisterLoader(registers: snapshots)
		let scope = [historyID, boardA.id]

		var filterVariants: [SearchFilters] = []
		var kinds = SearchFilters(registerBinIDs: Set(scope))
		kinds.kinds = [.link]
		filterVariants.append(kinds)

		var source = SearchFilters(registerBinIDs: Set(scope))
		source.sourceAppFilterIDs = [
			SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")
		]
		filterVariants.append(source)

		var date = SearchFilters(registerBinIDs: Set(scope))
		date.dateFilter = .today
		filterVariants.append(date)

		var combined = SearchFilters(registerBinIDs: Set(scope))
		combined.kinds = [.link]
		combined.sourceAppFilterIDs = [
			SourceAppFilterID(
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari"
			)
		]
		combined.dateFilter = .today
		filterVariants.append(combined)

		for query in ["", "cafe", "missing"] {
			for filters in filterVariants {
				let expected = try await production.summaries(
					onRegisterBins: scope,
					matching: query,
					filters: filters,
					now: now,
					calendar: calendar
				)
				let actual = try await local.summaries(
					onRegisterBins: scope,
					matching: query,
					filters: filters,
					now: now,
					calendar: calendar
				)
				#expect(actual == expected)
			}
		}

		#expect(
			try await local.sourceApps(onRegisterBins: scope)
				== (try await production.sourceApps(onRegisterBins: scope))
		)
	}
}
