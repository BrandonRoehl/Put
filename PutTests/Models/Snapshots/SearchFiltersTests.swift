import Foundation
import Testing

@testable import Put

struct SearchFiltersTests {
    private let historyID = PutboardIdentifiers.clipboardHistory

    @Test func defaultsToActivePutboardAndResetsToIt() {
        let other = UUID()
        var filters = SearchFilters(activePutboardID: historyID)
        #expect(filters.putboardIDs == [historyID])
        #expect(filters.selectedPutboardCount == 1)
        #expect(filters.isDefault(activePutboardID: historyID))
        #expect(!filters.isDefault(activePutboardID: other))

        filters.setPutboard(other, selected: true)
        #expect(filters.putboardIDs == [historyID, other])
        #expect(!filters.isDefault(activePutboardID: historyID))

        filters.reset(activePutboardID: historyID)
        #expect(filters.putboardIDs == [historyID])
        #expect(filters.isDefault(activePutboardID: historyID))
    }

    @Test func togglingAndExplicitSelectionNeverEmptyTheScope() {
        let first = UUID()
        let second = UUID()
        var filters = SearchFilters(activePutboardID: historyID)

        filters.togglePutboard(first)
        filters.togglePutboard(second)
        #expect(filters.putboardIDs == [historyID, first, second])

        filters.togglePutboard(historyID)
        #expect(filters.putboardIDs == [first, second])

        filters.togglePutboard(second)
        #expect(filters.putboardIDs == [first])

        filters.togglePutboard(first)
        #expect(filters.putboardIDs == [first])

        filters.setPutboard(first, selected: false)
        #expect(filters.putboardIDs == [first])

        filters.setPutboard(second, selected: true)
        filters.setPutboard(first, selected: false)
        #expect(filters.putboardIDs == [second])
    }

    @Test func normalizeRemovesInaccessiblePutboardsAndRestoresActiveFallback() {
        let other = UUID()
        let locked = UUID()
        var filters = SearchFilters(putboardIDs: [other, locked])

        filters.normalize(
            accessiblePutboardIDs: [historyID, other],
            activePutboardID: historyID
        )
        #expect(filters.putboardIDs == [other])

        filters.normalize(
            accessiblePutboardIDs: [historyID],
            activePutboardID: historyID
        )
        #expect(filters.putboardIDs == [historyID])
    }

    @Test func multiPutboardOrderSortsByEntryThenPutboardOrderThenStableID() {
        let base = Date(timeIntervalSince1970: 1_000)
        let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

        // Newer entry wins regardless of Putboard order.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base.addingTimeInterval(2),
                lhsPutboardIndex: 3,
                lhsID: highID,
                rhsEntry: base.addingTimeInterval(1),
                rhsPutboardIndex: 0,
                rhsID: lowID
            )
        )
        // Equal entry: earlier Putboard order wins regardless of UUID.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 0,
                lhsID: highID,
                rhsEntry: base,
                rhsPutboardIndex: 1,
                rhsID: lowID
            )
        )
        #expect(
            !StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsPutboardIndex: 0,
                rhsID: highID
            )
        )
        // Equal entry and Putboard: stable UUID ascending.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 1,
                lhsID: lowID,
                rhsEntry: base,
                rhsPutboardIndex: 1,
                rhsID: highID
            )
        )
        // Missing entry times sort last, then by Putboard order and ID.
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: base,
                lhsPutboardIndex: 5,
                lhsID: highID,
                rhsEntry: nil,
                rhsPutboardIndex: 0,
                rhsID: lowID
            )
        )
        #expect(
            StorageSnapshotSorting.multiPutboardRegisterOrder(
                lhsEntry: nil,
                lhsPutboardIndex: 0,
                lhsID: lowID,
                rhsEntry: nil,
                rhsPutboardIndex: 0,
                rhsID: highID
            )
        )
    }

    @Test func pureSearchMatchingKeepsCaseDiacriticAndEmptyQueryRules() {
        let text = RegisterSnapshot(
            id: UUID(),
            putboardID: historyID,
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
            putboardID: historyID,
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
        putboardID: UUID? = nil,
        kind: RegisterKind = .text,
        text: String? = "Café Link",
        bundleID: String? = nil,
        sourceAppName: String? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            putboardID: putboardID ?? historyID,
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
        var filters = SearchFilters(activePutboardID: historyID)
        #expect(filters.kinds.isEmpty)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.dateFilter == .any)
        #expect(filters.isDefault(activePutboardID: historyID))
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 0)
        #expect(!filters.hasKindFilters)
        #expect(!filters.hasSourceAppFilters)
        #expect(!filters.hasDateFilter)
        #expect(!filters.hasAdditionalFilters)

        let other = UUID()
        let source = SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        filters.setPutboard(other, selected: true)
        filters.setKind(.link, selected: true)
        filters.setSourceApp(source, selected: true)
        filters.setDateFilter(.last7Days)
        #expect(!filters.isDefault(activePutboardID: historyID))
        #expect(filters.hasAdditionalFilters)
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 4)

        filters.reset(activePutboardID: historyID)
        #expect(filters == SearchFilters(activePutboardID: historyID))
        #expect(filters.kinds.isEmpty)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.dateFilter == .any)
        #expect(filters.isDefault(activePutboardID: historyID))
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 0)
    }

    @Test func kindsSupportMultiSelectAndEmptyMeansAllKinds() {
        var filters = SearchFilters(activePutboardID: historyID)
        filters.toggleKind(.link)
        filters.toggleKind(.image)
        #expect(filters.kinds == [.link, .image])
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 1)

        filters.setKind(.link, selected: false)
        #expect(filters.kinds == [.image])
        filters.toggleKind(.image)
        #expect(filters.kinds.isEmpty)
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 0)

        filters.setKind(.richText, selected: true)
        filters.setKind(.files, selected: true)
        #expect(filters.kinds == [.richText, .files])
        #expect(Set(RegisterKind.allCases) == [.text, .richText, .link, .image, .files])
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

        var filters = SearchFilters(activePutboardID: historyID)
        filters.toggleSourceApp(fallback)
        #expect(filters.sourceAppFilterIDs == [fallback])
        filters.toggleSourceApp(fallback)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        filters.setSourceApp(bundled, selected: true)
        #expect(filters.sourceAppFilterIDs == [bundled])
        filters.setSourceApp(bundled, selected: false)
        #expect(filters.sourceAppFilterIDs.isEmpty)
        #expect(filters.activeFilterGroupCount(activePutboardID: historyID) == 0)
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

        var filters = SearchFilters(activePutboardID: historyID)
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
        let noSourceFilter = SearchFilters(activePutboardID: historyID)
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

        var filters = SearchFilters(activePutboardID: historyID)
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

        // Empty query ignores every filter group.
        #expect(filters.matches(matching, query: "", now: now, calendar: calendar))
        #expect(
            filters.matches(
                register(kind: .image, text: "anything", captureTime: nil),
                query: "",
                now: now,
                calendar: calendar
            )
        )
        #expect(
            register(kind: .image, text: "anything", captureTime: nil).matchesSearch(
                "",
                filters: filters,
                now: now,
                calendar: calendar
            )
        )

        // Empty groups are inert.
        let empty = SearchFilters(activePutboardID: historyID)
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

        var dateOnly = SearchFilters(activePutboardID: historyID)
        dateOnly.dateFilter = .last7Days
        #expect(dateOnly.matches(register(captureTime: recent), now: now, calendar: calendar))
        #expect(!dateOnly.matches(register(captureTime: old), now: now, calendar: calendar))
        #expect(!dateOnly.matches(register(captureTime: nil), now: now, calendar: calendar))

        var sourceOnly = SearchFilters(activePutboardID: historyID)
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
