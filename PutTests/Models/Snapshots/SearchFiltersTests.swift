import Foundation
import Testing

@testable import Put

struct SearchFiltersTests {
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    @Test func defaultsToActiveRegisterBinAndResetsToIt() {
        let other = UUID()
        var filters = SearchFilters(activeRegisterBinID: historyID)
        #expect(filters.registerBinIDs == [historyID])
        #expect(filters.selectedRegisterBinCount == 1)
        #expect(filters.isDefault(activeRegisterBinID: historyID))
        #expect(!filters.isDefault(activeRegisterBinID: other))

        filters.setRegisterBin(other, selected: true)
        #expect(filters.registerBinIDs == [historyID, other])
        #expect(!filters.isDefault(activeRegisterBinID: historyID))

        filters.reset(activeRegisterBinID: historyID)
        #expect(filters.registerBinIDs == [historyID])
        #expect(filters.isDefault(activeRegisterBinID: historyID))
    }

    @Test func togglingAndExplicitSelectionNeverEmptyTheScope() {
        let first = UUID()
        let second = UUID()
        var filters = SearchFilters(activeRegisterBinID: historyID)

        filters.toggleRegisterBin(first)
        filters.toggleRegisterBin(second)
        #expect(filters.registerBinIDs == [historyID, first, second])

        filters.toggleRegisterBin(historyID)
        #expect(filters.registerBinIDs == [first, second])

        filters.toggleRegisterBin(second)
        #expect(filters.registerBinIDs == [first])

        filters.toggleRegisterBin(first)
        #expect(filters.registerBinIDs == [first])

        filters.setRegisterBin(first, selected: false)
        #expect(filters.registerBinIDs == [first])

        filters.setRegisterBin(second, selected: true)
        filters.setRegisterBin(first, selected: false)
        #expect(filters.registerBinIDs == [second])
    }

    @Test func normalizeRemovesInaccessibleRegisterBinsAndRestoresActiveFallback() {
        let other = UUID()
        let locked = UUID()
        var filters = SearchFilters(registerBinIDs: [other, locked])

        filters.normalize(
            accessibleRegisterBinIDs: [historyID, other],
            activeRegisterBinID: historyID
        )
        #expect(filters.registerBinIDs == [other])

        filters.normalize(
            accessibleRegisterBinIDs: [historyID],
            activeRegisterBinID: historyID
        )
        #expect(filters.registerBinIDs == [historyID])
    }

    @Test func multiRegisterBinOrderSortsByEntryThenRegisterBinOrderThenStableID() {
        let base = Date(timeIntervalSince1970: 1_000)
        let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        // Newer entry wins regardless of RegisterBin order.
        #expect(
            StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: base.addingTimeInterval(2),
                lhsRegisterBinIndex: 3,
                lhsID: highID,
                rhsEntry: base.addingTimeInterval(1),
                rhsRegisterBinIndex: 0,
                rhsID: lowID
            )
        )
        // Equal entry: earlier RegisterBin order wins regardless of UUID.
        #expect(
            StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: base,
                lhsRegisterBinIndex: 0,
                lhsID: highID,
                rhsEntry: base,
                rhsRegisterBinIndex: 1,
                rhsID: lowID
            )
        )
        #expect(
            !StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: base,
                lhsRegisterBinIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsRegisterBinIndex: 0,
                rhsID: highID
            )
        )
        // Equal entry and RegisterBin: stable UUID ascending.
        #expect(
            StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: base,
                lhsRegisterBinIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsRegisterBinIndex: 1,
                rhsID: highID
            )
        )
        // Missing entry times sort last, then by RegisterBin order and ID.
        #expect(
            StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: base,
                lhsRegisterBinIndex: 5,
                lhsID: highID,
                rhsEntry: nil,
                rhsRegisterBinIndex: 0,
                rhsID: lowID
            )
        )
        #expect(
            StorageSnapshotSorting.multiRegisterBinRegisterOrder(
                lhsEntry: nil,
                lhsRegisterBinIndex: 0,
                lhsID: lowID,
                rhsEntry: nil,
                rhsRegisterBinIndex: 0,
                rhsID: highID
            )
        )
    }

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

    // MARK: - Kind, Source app, and capture date filters

    private func testCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    private func localDate(
        _ calendar: Calendar,
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0,
        minute: Int = 0,
        second: Int = 0
    ) -> Date {
        calendar.date(
            from: DateComponents(
                year: year,
                month: month,
                day: day,
                hour: hour,
                minute: minute,
                second: second
            )
        )!
    }

    private func register(
        id: UUID = UUID(),
        registerBinID: UUID? = nil,
        kind: RegisterKind = .text,
        text: String? = "Café Link",
        bundleID: String? = nil,
        sourceAppName: String? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: registerBinID ?? historyID,
            kind: kind,
            text: text,
            sourceAppBundleID: bundleID,
            sourceAppName: sourceAppName,
            isSyncEligible: kind.supportsSync,
            captureTime: captureTime,
            entryTime: entryTime ?? captureTime
        )
    }

    @Test func defaultFiltersHaveEmptyOptionalGroupsAndResetClearsEveryGroup() {
        var filters = SearchFilters(activeRegisterBinID: historyID)
        #expect(filters.kinds.isEmpty)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.dateFilter == .any)
        #expect(filters.isDefault(activeRegisterBinID: historyID))
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
        #expect(!filters.hasKindFilters)
        #expect(!filters.hasSourceAppFilters)
        #expect(!filters.hasDateFilter)
        #expect(!filters.hasAdditionalFilters)

        let other = UUID()
        let source = SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        filters.setRegisterBin(other, selected: true)
        filters.setKind(.link, selected: true)
        filters.setSourceApp(source, selected: true)
        filters.setDateFilter(.last7Days)
        #expect(!filters.isDefault(activeRegisterBinID: historyID))
        #expect(filters.hasAdditionalFilters)
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 5)

        filters.reset(activeRegisterBinID: historyID)
        #expect(filters == SearchFilters(activeRegisterBinID: historyID))
        #expect(filters.kinds.isEmpty)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.dateFilter == .any)
        #expect(filters.isDefault(activeRegisterBinID: historyID))
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
    }

    @Test func kindsSupportMultiSelectAndEmptyMeansAllKinds() {
        var filters = SearchFilters(activeRegisterBinID: historyID)
        filters.toggleKind(.link)
        filters.toggleKind(.image)
        #expect(filters.kinds == [.link, .image])
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 2)

        filters.setKind(.link, selected: false)
        #expect(filters.kinds == [.image])
        filters.toggleKind(.image)
        #expect(filters.kinds.isEmpty)
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)

        filters.setKind(.richText, selected: true)
        filters.setKind(.files, selected: true)
        #expect(filters.kinds == [.richText, .files])
        #expect(Set(RegisterKind.allCases) == [.text, .richText, .link, .image, .files])
    }

    @Test func activeFilterCountCountsEverySelectedValueAcrossAllGroups() {
        var filters = SearchFilters(activeRegisterBinID: historyID)
        let boardB = UUID()
        let boardC = UUID()
        let safari = SourceAppFilterID(bundleID: "com.apple.Safari")
        let notes = SourceAppFilterID(displayName: "Notes")
        filters.setRegisterBin(boardB, selected: true)
        filters.setRegisterBin(boardC, selected: true)
        filters.setKind(.link, selected: true)
        filters.setKind(.image, selected: true)
        filters.setSourceApp(safari, selected: true)
        filters.setSourceApp(notes, selected: true)
        filters.setDateFilter(.today)
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 8)
    }

    @Test func sourceAppFilterIDPrefersBundleIdentifierAndHasStableNameFallback() {
        let bundled = SourceAppFilterID(bundleID: " com.apple.Safari ", sourceAppName: "Safari")
        #expect(bundled.bundleIdentifier == "com.apple.Safari")
        #expect(bundled.fallbackDisplayName == nil)
        #expect(bundled.isValid)
        #expect(bundled.rawValue == "com.apple.Safari")

        let fallback = SourceAppFilterID(bundleID: nil, sourceAppName: " Notes ")
        #expect(fallback.bundleIdentifier == nil)
        #expect(fallback.fallbackDisplayName == "Notes")
        #expect(fallback.isValid)
        #expect(fallback == SourceAppFilterID(displayName: "Notes"))
        #expect(fallback != SourceAppFilterID(displayName: "notes"))
        #expect(fallback != SourceAppFilterID(bundleID: "Notes"))

        let emptyBundleFallsBack = SourceAppFilterID(bundleID: "  ", sourceAppName: "Safari")
        #expect(emptyBundleFallsBack.fallbackDisplayName == "Safari")
        #expect(emptyBundleFallsBack == SourceAppFilterID(bundleID: nil, sourceAppName: "Safari"))

        #expect(SourceAppFilterID.resolve(bundleID: nil, sourceAppName: nil) == nil)
        #expect(SourceAppFilterID.resolve(bundleID: "  ", sourceAppName: " ") == nil)
        #expect(SourceAppFilterID.resolve(bundleID: "com.apple.Safari", sourceAppName: "Safari") == bundled)
        #expect(SourceAppFilterID.resolve(bundleID: "", sourceAppName: "Notes") == fallback)

        var filters = SearchFilters(activeRegisterBinID: historyID)
        filters.toggleSourceApp(fallback)
        #expect(filters.sourceAppFilterIDs == [fallback])
        filters.toggleSourceApp(fallback)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        filters.setSourceApp(bundled, selected: true)
        #expect(filters.sourceAppFilterIDs == [bundled])
        filters.setSourceApp(bundled, selected: false)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.activeFilterCount(activeRegisterBinID: historyID) == 0)
    }

    @Test func sourceAppOptionsDeduplicateFallbacksPreferNamesAndSortDeterministically() {
        let options = SearchSourceAppOption.options(from: [
            register(bundleID: "com.apple.Safari", sourceAppName: "Safari"),
            register(bundleID: "com.apple.Safari", sourceAppName: "Safari"),
            register(bundleID: nil, sourceAppName: "Notes"),
            register(bundleID: nil, sourceAppName: "Notes"),
            register(bundleID: "com.example.zeta", sourceAppName: nil),
            register(bundleID: nil, sourceAppName: nil),
        ])
        #expect(options.map(\.displayName) == ["com.example.zeta", "Notes", "Safari"])
        #expect(
            options.map(\.id) == [
                SourceAppFilterID(bundleID: "com.example.zeta", sourceAppName: nil),
                SourceAppFilterID(bundleID: nil, sourceAppName: "Notes"),
                SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari"),
            ]
        )
        #expect(
            SearchSourceAppOption.options(from: [
                register(bundleID: "com.example.app", sourceAppName: nil),
                register(bundleID: "com.example.app", sourceAppName: "Example"),
            ]).map(\.displayName) == ["Example"]
        )
    }

    @Test func sourceAppFilterMatchesBundleOrFallbackAndExcludesMissingSourceApp() {
        let safariBundle = SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        let safariFallback = SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")

        var filters = SearchFilters(activeRegisterBinID: historyID)
        filters.setSourceApp(safariBundle, selected: true)
        let bundled = register(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        let fallbackOnly = register(bundleID: nil, sourceAppName: "Safari")
        let missing = register(bundleID: nil, sourceAppName: nil)
        let other = register(bundleID: "com.apple.Notes", sourceAppName: "Notes")

        #expect(filters.matches(bundled))
        #expect(!filters.matches(fallbackOnly))
        #expect(!filters.matches(missing))
        #expect(!filters.matches(other))

        // Empty Source app group is inert and includes registers without one.
        let noSourceFilter = SearchFilters(activeRegisterBinID: historyID)
        #expect(noSourceFilter.matches(bundled))
        #expect(noSourceFilter.matches(fallbackOnly))
        #expect(noSourceFilter.matches(missing))

        filters.setSourceApp(safariBundle, selected: false)
        filters.setSourceApp(safariFallback, selected: true)
        #expect(filters.matches(fallbackOnly))
        #expect(!filters.matches(bundled))
        #expect(filters.matches(register(bundleID: "", sourceAppName: "Safari")))
        #expect(!filters.matches(register(bundleID: nil, sourceAppName: " safari ")))
        #expect(!filters.matches(missing))
        #expect(missing.sourceAppFilterID == nil)
        #expect(bundled.sourceAppFilterID == safariBundle)
        #expect(fallbackOnly.sourceAppFilterID == safariFallback)
    }

    @Test func datePresetsUseLocalCalendarDayBoundaries() {
        let calendar = testCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15, minute: 30)
        let todayStart = localDate(calendar, year: 2026, month: 3, day: 15)
        let tomorrowStart = localDate(calendar, year: 2026, month: 3, day: 16)
        let sevenDayStart = localDate(calendar, year: 2026, month: 3, day: 9)
        let thirtyDayStart = localDate(calendar, year: 2026, month: 2, day: 14)

        #expect(SearchDateFilter.any.lowerBound(now: now, calendar: calendar) == nil)
        #expect(SearchDateFilter.any.upperBound(now: now, calendar: calendar) == nil)
        #expect(SearchDateFilter.any.dateInterval(now: now, calendar: calendar) == nil)
        #expect(SearchDateFilter.any.includes(captureTime: nil, now: now, calendar: calendar))
        #expect(SearchDateFilter.any.matches(captureTime: nil, now: now, calendar: calendar))

        #expect(SearchDateFilter.today.lowerBound(now: now, calendar: calendar) == todayStart)
        #expect(SearchDateFilter.today.upperBound(now: now, calendar: calendar) == tomorrowStart)
        #expect(SearchDateFilter.today.includes(captureTime: todayStart, now: now, calendar: calendar))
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
        #expect(!SearchDateFilter.today.includes(captureTime: nil, now: now, calendar: calendar))

        #expect(
            SearchDateFilter.last7Days.lowerBound(now: now, calendar: calendar) == sevenDayStart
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
        #expect(!SearchDateFilter.last7Days.includes(captureTime: nil, now: now, calendar: calendar))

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
        #expect(!SearchDateFilter.last30Days.includes(captureTime: nil, now: now, calendar: calendar))

        // A day before DST spring-forward still uses local midnight, not 24h offsets.
        let dstNow = localDate(calendar, year: 2026, month: 3, day: 9, hour: 10)
        let dstSevenDayStart = localDate(calendar, year: 2026, month: 3, day: 3)
        #expect(
            SearchDateFilter.last7Days.lowerBound(now: dstNow, calendar: calendar)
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

    @Test func allFilterGroupsCombineWithQueryAndRespectMissingFieldsAndEmptyGroups() {
        let calendar = testCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
        let old = localDate(calendar, year: 2026, month: 2, day: 1, hour: 9)
        let safari = SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")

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
        #expect(filters.matches(matching, query: "CAFE", now: now, calendar: calendar))
        #expect(
            matching.matchesSearch("cafe\u{301}", filters: filters, now: now, calendar: calendar)
        )
        #expect(!filters.matches(matching, query: "missing", now: now, calendar: calendar))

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
        #expect(filters.matches(matching, query: "", now: now, calendar: calendar))
        #expect(
            !filters.matches(
                register(kind: .image, text: "anything", captureTime: nil),
                query: "",
                now: now,
                calendar: calendar
            )
        )
        #expect(
            !register(kind: .image, text: "anything", captureTime: nil).matchesSearch(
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

    @Test func sourceAppAndDateFiltersCombineIndependently() {
        let calendar = testCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
        let old = localDate(calendar, year: 2026, month: 2, day: 1, hour: 9)
        let fallback = SourceAppFilterID(bundleID: nil, sourceAppName: "Notes")

        var dateOnly = SearchFilters(activeRegisterBinID: historyID)
        dateOnly.dateFilter = .last7Days
        #expect(dateOnly.matches(register(captureTime: recent), now: now, calendar: calendar))
        #expect(!dateOnly.matches(register(captureTime: old), now: now, calendar: calendar))
        #expect(!dateOnly.matches(register(captureTime: nil), now: now, calendar: calendar))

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
