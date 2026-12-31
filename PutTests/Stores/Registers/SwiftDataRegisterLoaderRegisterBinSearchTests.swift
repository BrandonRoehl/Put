import Foundation
import Testing

@testable import Put

struct SwiftDataRegisterLoaderRegisterBinSearchTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func textRegister(
        _ text: String,
        id: UUID = UUID(),
        boardID: UUID,
        time: TimeInterval
    ) -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        return RegisterSnapshot(
            id: id,
            registerBinID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    @Test func crossRegisterBinSearchOrdersByEntryTimeThenRegisterBinOrderThenStableID()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .blue, at: base)
        let boardB = try store.createRegisterBin(name: "B", color: .green, at: base)
        let lowID = UUID(uuidString: "00000000-0000-0000-0000-000000000011")!
        let highID = UUID(uuidString: "00000000-0000-0000-0000-000000000022")!

        let h60 = textRegister("Needle History 60", boardID: historyID, time: 60)
        let a60 = textRegister("Needle A 60", boardID: boardA.id, time: 60)
        let b60 = textRegister("Needle B 60", boardID: boardB.id, time: 60)
        let aTieLow = textRegister(
            "Needle A Tie Low",
            id: lowID,
            boardID: boardA.id,
            time: 40
        )
        let aTieHigh = textRegister(
            "Needle A Tie High",
            id: highID,
            boardID: boardA.id,
            time: 40
        )
        let b40 = textRegister("Needle B 40", boardID: boardB.id, time: 40)
        let a20 = textRegister("Needle A 20", boardID: boardA.id, time: 20)
        let b20 = textRegister("Needle B 20", boardID: boardB.id, time: 20)
        let noise = textRegister("Unrelated", boardID: boardA.id, time: 99)
        for register in [h60, a60, b60, aTieLow, aTieHigh, b40, a20, b20, noise] {
            try store.saveRegister(register)
        }

        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )

        let multi = try await loader.summaries(
            onRegisterBins: [historyID, boardA.id, boardB.id],
            matching: "needle"
        )
        #expect(
            multi.visible.map(\.id) == [
                h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id,
            ]
        )
        #expect([h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id].allSatisfy { id in
            multi.visible.first { $0.id == id }?.registerBinID != nil
        })
        #expect(multi.active.count == 9)
        #expect(multi.active.map(\.id) == [noise.id] + multi.visible.map(\.id))

        let summaryFetches = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(summaryFetches.count == 2)
        #expect(summaryFetches.allSatisfy { $0.properties == ["id", "entryTime", "registerBinID"] })
        #expect(
            summaryFetches.allSatisfy { observation in
                let properties = observation.properties ?? []
                return !properties.contains("searchableText")
                    && !properties.contains("snapshotPayload")
                    && !properties.contains("localPayload")
                    && !properties.contains("localMetadataPayload")
            }
        )
        #expect(summaryFetches.map(\.resultCount) == [9, 8])

        let onlyAB = try await loader.summaries(
            onRegisterBins: [boardA.id, boardB.id],
            matching: "needle"
        )
        #expect(
            onlyAB.visible.map(\.id) == [
                a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id,
            ]
        )
        #expect(!onlyAB.visible.contains { $0.id == h60.id })

        let onlyB = try await loader.summaries(
            onRegisterBins: [boardB.id],
            matching: "needle"
        )
        #expect(onlyB.visible.map(\.id) == [b60.id, b40.id, b20.id])
        #expect(onlyB.visible.allSatisfy { $0.registerBinID == boardB.id })

        let singleA = try await loader.summaries(
            onRegisterBin: boardA.id,
            matching: "needle"
        )
        #expect(
            singleA.visible.map(\.id) == [
                a60.id, aTieLow.id, aTieHigh.id, a20.id,
            ]
        )
        #expect(singleA.visible.allSatisfy { $0.registerBinID == boardA.id })
    }

    @Test func multiRegisterBinSearchMatchesAcrossFieldsAndBackfillsLegacyRows()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .blue, at: base)
        let boardB = try store.createRegisterBin(name: "B", color: .green, at: base)
        let richData = try #require(
            RichTextCodec.encode(
                NSAttributedString(string: "Café Rich Needle"),
                type: .rtf
            )
        )
        let rich = RegisterSnapshot(
            id: UUID(),
            registerBinID: boardA.id,
            kind: .richText,
            snapshotPayload: try JSONEncoder().encode(
                PasteboardSnapshot(items: [
                    PasteboardItemSnapshot(representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.rtf,
                            data: richData
                        )
                    ])
                ])
            ),
            isSyncEligible: true,
            captureTime: base.addingTimeInterval(2),
            entryTime: base.addingTimeInterval(2),
            updatedAt: base.addingTimeInterval(2)
        )
        try store.saveRegister(rich)
        try store.saveRegister(
            textRegister(
                "UniqueA",
                boardID: boardA.id,
                time: 3
            )
        )
        let sourceNote = textRegister(
            "Cafe Source Note",
            boardID: boardB.id,
            time: 1
        )
        try store.saveRegister(sourceNote)
        let legacyID = UUID()
        try SearchBackfillFixtures.insertLegacy(
            into: store,
            id: legacyID,
            registerBinID: boardB.id,
            text: "Legacy Café Note",
            entryTime: base.addingTimeInterval(4)
        )
        try store.context.save()

        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2
        )
        let result = try await loader.summaries(
            onRegisterBins: [boardA.id, boardB.id],
            matching: "cafe"
        )
        #expect(result.visible.map(\.id) == [legacyID, rich.id, sourceNote.id])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
    }

    @Test func cancelsAfterFirstMultiRegisterBinFetchBeforeSearchFetch() async throws {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .blue, at: base)
        let boardB = try store.createRegisterBin(name: "B", color: .green, at: base)
        try store.saveRegister(
            textRegister("Needle One", boardID: boardA.id, time: 1)
        )
        try store.saveRegister(
            textRegister("Needle Two", boardID: boardB.id, time: 2)
        )
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { observation in
                fetches.record(observation)
                if case .summaries = observation.purpose {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        )

        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.summaries(
                    onRegisterBins: [boardA.id, boardB.id],
                    matching: "needle"
                )
            }.value
        }
        let summaryFetches = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(summaryFetches.count == 1)
        #expect(summaryFetches.first?.properties == ["id", "entryTime", "registerBinID"])
    }

    @Test func emptyScopeReturnsEmptyWithoutStorageFetches() async throws {
        let store = try makeStore()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let result = try await loader.summaries(onRegisterBins: [], matching: "needle")
        #expect(result.active.isEmpty)
        #expect(result.visible.isEmpty)
        #expect(fetches.observations.isEmpty)
    }

    // MARK: - Kind, Source app, and capture date filters

    private func filterCalendar() -> Calendar {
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
        hour: Int = 0
    ) -> Date {
        calendar.date(
            from: DateComponents(year: year, month: month, day: day, hour: hour)
        )!
    }

    private func filteredRegister(
        _ text: String,
        kind: RegisterKind = .text,
        boardID: UUID,
        bundleID: String? = nil,
        sourceAppName: String? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        id: UUID = UUID()
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: boardID,
            kind: kind,
            text: text,
            sourceAppBundleID: bundleID,
            sourceAppName: sourceAppName,
            isSyncEligible: kind.supportsSync,
            captureTime: captureTime,
            entryTime: entryTime ?? captureTime,
            updatedAt: entryTime ?? captureTime
        )
    }

    @Test func filteredSearchCombinesGroupsHonorsMissingFieldsAndKeepsOrderingAndScope()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .blue, at: base)
        let boardB = try store.createRegisterBin(name: "B", color: .green, at: base)
        let calendar = filterCalendar()
        let now = localDate(calendar, year: 2026, month: 3, day: 15, hour: 15)
        let todayStart = localDate(calendar, year: 2026, month: 3, day: 15)
        let today = localDate(calendar, year: 2026, month: 3, day: 15, hour: 9)
        let recent = localDate(calendar, year: 2026, month: 3, day: 12, hour: 9)
        let old = localDate(calendar, year: 2026, month: 3, day: 1, hour: 9)
        let justBeforeToday = todayStart.addingTimeInterval(-1)

        let hLinkToday = filteredRegister(
            "Needle History Link Today",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: today
        )
        let hTextToday = filteredRegister(
            "Needle History Text Today",
            kind: .text,
            boardID: historyID,
            captureTime: localDate(calendar, year: 2026, month: 3, day: 15, hour: 10)
        )
        let hLinkOld = filteredRegister(
            "Needle History Link Old",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: old
        )
        let hBoundaryBefore = filteredRegister(
            "Needle History Boundary Before",
            kind: .link,
            boardID: historyID,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: justBeforeToday
        )
        let aLinkRecent = filteredRegister(
            "Needle A Link Recent",
            kind: .link,
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: recent
        )
        let aImageToday = filteredRegister(
            "Needle A Image Today",
            kind: .image,
            boardID: boardA.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari",
            captureTime: todayStart
        )
        let bLinkFallback = filteredRegister(
            "Needle B Link Fallback",
            kind: .link,
            boardID: boardB.id,
            sourceAppName: "Safari",
            captureTime: today
        )
        let bMissingSource = filteredRegister(
            "Needle B Missing Source",
            kind: .link,
            boardID: boardB.id,
            captureTime: today
        )
        let bMissingCapture = filteredRegister(
            "Needle B Missing Capture",
            kind: .link,
            boardID: boardB.id,
            bundleID: "com.apple.Safari",
            sourceAppName: "Safari"
        )
        let bOutOfScope = filteredRegister(
            "Needle B Other",
            kind: .text,
            boardID: boardB.id,
            captureTime: today
        )
        for register in [
            hLinkToday, hTextToday, hLinkOld, hBoundaryBefore, aLinkRecent,
            aImageToday, bLinkFallback, bMissingSource, bMissingCapture, bOutOfScope,
        ] {
            try store.saveRegister(register)
        }

        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )

        // Default filters preserve single-RegisterBin newest-entered order and scope.
        var filters = SearchFilters(registerBinIDs: [historyID])
        let unfiltered = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(
            unfiltered.visible.map(\.id) == [
                hTextToday.id, hLinkToday.id, hBoundaryBefore.id, hLinkOld.id,
            ]
        )
        #expect(unfiltered.active.count == 4)

        // Kind filter alone (multi-select) excludes other kinds.
        filters.kinds = [.link]
        let linksOnly = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(
            linksOnly.visible.map(\.id) == [hLinkToday.id, hBoundaryBefore.id, hLinkOld.id]
        )

        // Source app filter matches bundle ID and excludes missing Source apps.
        filters.kinds = []
        filters.sourceAppFilterIDs = [
            SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        ]
        let bundleSource = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(
            bundleSource.visible.map(\.id) == [
                hLinkToday.id, hBoundaryBefore.id, hLinkOld.id,
            ]
        )

        // Fallback Source app ID matches only registers without a bundle ID.
        filters.sourceAppFilterIDs = [
            SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")
        ]
        let fallbackSource = try await loader.summaries(
            onRegisterBins: [historyID, boardA.id, boardB.id],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(fallbackSource.visible.map(\.id) == [bLinkFallback.id])

        // Date presets use local calendar midnight boundaries and exclude missing times.
        filters.sourceAppFilterIDs = []
        filters.dateFilter = .today
        let todayOnly = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(todayOnly.visible.map(\.id) == [hTextToday.id, hLinkToday.id])

        filters.dateFilter = .last7Days
        let lastSeven = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(
            lastSeven.visible.map(\.id) == [
                hTextToday.id, hLinkToday.id, hBoundaryBefore.id,
            ]
        )

        // Multiple filter groups combine with query and selected RegisterBin scope only.
        filters.kinds = [.link]
        filters.sourceAppFilterIDs = [
            SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
        ]
        filters.dateFilter = .last7Days
        let combinedScope = [historyID, boardA.id]
        let combined = try await loader.summaries(
            onRegisterBins: combinedScope,
            matching: "needle",
            filters: filters,
            now: now,
            calendar: calendar
        )
        // Multi-RegisterBin order: entryTime descending, then RegisterBin order, then ID.
        #expect(
            combined.visible.map(\.id) == [
                hLinkToday.id, hBoundaryBefore.id, aLinkRecent.id,
            ]
        )
        #expect(!combined.visible.contains { $0.id == bLinkFallback.id })
        #expect(!combined.visible.contains { $0.id == bMissingSource.id })
        #expect(!combined.visible.contains { $0.id == bMissingCapture.id })
        #expect(!combined.visible.contains { $0.id == bOutOfScope.id })

        // An empty query removes the text constraint and keeps every field filter.
        let noMatch = try await loader.summaries(
            onRegisterBins: combinedScope,
            matching: "not-present",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(noMatch.visible.isEmpty)
        let emptyQuery = try await loader.summaries(
            onRegisterBins: combinedScope,
            matching: "",
            filters: filters,
            now: now,
            calendar: calendar
        )
        #expect(emptyQuery.active.count == 6)
        #expect(emptyQuery.visible == combined.visible)

        // Both midnight boundaries are correct in storage-driven search too.
        var boundaryFilters = SearchFilters(registerBinIDs: [historyID])
        boundaryFilters.dateFilter = .today
        let boundary = try await loader.summaries(
            onRegisterBins: [historyID],
            matching: "needle",
            filters: boundaryFilters,
            now: now,
            calendar: calendar
        )
        #expect(boundary.visible.map(\.id) == [hTextToday.id, hLinkToday.id])
        #expect(!boundary.visible.contains { $0.id == hBoundaryBefore.id })
    }

    @Test func filteredSummaryFetchShapeStaysBoundedAndSourceAppsAreLightweightAndDistinct()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .blue, at: base)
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
            SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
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
        #expect(summaryFetches.first?.properties == ["id", "entryTime", "registerBinID"])
        #expect(
            summaryFetches.last?.properties == [
                "id", "entryTime", "registerBinID", "kindRawValue", "sourceAppBundleID",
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
        let filterOnlyFetches = fetches.observations.filter { $0.purpose == .summaries(query: "") }
        #expect(filterOnlyFetches.count == 1)
        #expect(filterOnlyFetches.first?.properties == summaryFetches.last?.properties)

        // Source app options read only Source app columns once and deduplicate.
        let options = try await loader.sourceApps(onRegisterBins: scope)
        #expect(options.map(\.displayName) == ["Notes", "Safari"])
        let sourceAppFetches = fetches.observations.filter { $0.purpose == .sourceApps }
        #expect(sourceAppFetches.count == 1)
        #expect(sourceAppFetches.first?.properties == ["sourceAppBundleID", "sourceAppName"])
        #expect(sourceAppFetches.first?.resultCount == 12)

        // Empty scope returns nothing without a storage fetch.
        let beforeEmpty = fetches.observations.count
        #expect(try await loader.sourceApps(onRegisterBins: []).isEmpty)
        #expect(fetches.observations.count == beforeEmpty)
    }

    @Test func sourceAppFetchHonorsCancellationAfterStorageRead() async throws {
        let store = try makeStore()
        try store.saveRegister(
            filteredRegister(
                "Needle",
                boardID: historyID,
                bundleID: "com.apple.Safari",
                sourceAppName: "Safari",
                captureTime: base
            )
        )
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { observation in
                if observation.purpose == .sourceApps {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        )
        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.sourceApps(onRegisterBins: [historyID])
            }.value
        }
    }
}
