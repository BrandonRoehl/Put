import Foundation
import Testing

@testable import Put

private nonisolated final class LocalLoaderMissingReferenceStub: MissingReferenceChecking,
    @unchecked Sendable
{
    private let missingByID: [UUID: [MissingFileReference]]

    init(_ missingByID: [UUID: [MissingFileReference]]) {
        self.missingByID = missingByID
    }

    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference] {
        missingByID[register.id] ?? []
    }
}

struct LocalRegisterLoaderTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory
    private let fixedNow = Date(timeIntervalSince1970: 1_700_001_000)

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func save(
        _ register: RegisterSnapshot,
        in store: SwiftDataPutStore
    ) throws -> RegisterSnapshot {
        try store.saveRegister(register)
        return register
    }

    @Test func localAdapterMatchesProductionSummariesSearchPresentationsAndSnapshots()
        async throws
    {
        let store = try makeStore()
        let oldest = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .text,
                text: "Café Notes",
                sourceAppName: "Notes",
                isSyncEligible: true,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            ),
            in: store
        )
        let linkSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data("https://example.com/Unique-Path".utf8)
                )
            ])
        ])
        let link = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .link,
                snapshotPayload: try JSONEncoder().encode(linkSnapshot),
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(1),
                entryTime: base.addingTimeInterval(1),
                updatedAt: base.addingTimeInterval(1)
            ),
            in: store
        )
        let newest = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .text,
                text: "Newest",
                sourceAppName: "Safari",
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(2),
                entryTime: base.addingTimeInterval(2),
                updatedAt: base.addingTimeInterval(2)
            ),
            in: store
        )
        let otherBoard = try store.createRegisterBin(name: "Other", color: .blue, at: base)
        _ = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: otherBoard.id,
                kind: .text,
                text: "Other board",
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(3),
                entryTime: base.addingTimeInterval(3),
                updatedAt: base.addingTimeInterval(3)
            ),
            in: store
        )
        let snapshots = try store.registers()
        let now = fixedNow
        let makePresentation: SwiftDataRegisterLoader.PresentationBuilder = {
            RegisterCardPresentationBuilder.make(
                register: $0,
                missingReferences: $1,
                now: now
            )
        }
        let production = SwiftDataRegisterLoader(
            container: store.container,
            makePresentation: makePresentation
        )
        let local = LocalRegisterLoader(
            registers: snapshots,
            makePresentation: makePresentation
        )

        for query in ["", "CAFE", "unique-path", "safari", "missing"] {
            let expected = try await production.summaries(
                onRegisterBin: historyID,
                matching: query
            )
            let actual = try await local.summaries(
                onRegisterBin: historyID,
                matching: query
            )
            #expect(actual == expected)
        }
        #expect(
            try await local.summaries(onRegisterBin: otherBoard.id, matching: "").active
                .count == 1
        )

        let requested = [link.id, oldest.id, newest.id, oldest.id, UUID()]
        let expectedLoaded = try await production.loadRegisters(ids: requested)
        let actualLoaded = try await local.loadRegisters(ids: requested)
        #expect(actualLoaded.map(\.snapshot) == expectedLoaded.map(\.snapshot))
        #expect(
            actualLoaded.map(\.presentation.metadata)
                == expectedLoaded.map(\.presentation.metadata)
        )
        #expect(
            actualLoaded.map(\.presentation.missingReferences)
                == expectedLoaded.map(\.presentation.missingReferences)
        )

        #expect(try await local.loadSnapshot(id: newest.id) == newest)
        #expect(try await local.loadSnapshot(id: UUID()) == nil)
        #expect(await local.canCommit(newest))
        #expect(await production.canCommit(newest))
    }

    @Test func localAdapterMatchesProductionMissingReferenceAndHealthBehavior() async throws {
        let store = try makeStore()
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "gone.txt",
                    originalPath: "/tmp/gone.txt",
                    kind: .securityScopedBookmark(Data())
                )
            ]
        )
        let fileRegister = try save(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: historyID,
                kind: .files,
                localMetadataPayload: try JSONEncoder().encode(metadata),
                isSyncEligible: false,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            ),
            in: store
        )
        let missing = [MissingFileReference(index: 0, displayName: "gone.txt")]
        let production = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: LocalLoaderMissingReferenceStub([fileRegister.id: missing])
        )
        let local = LocalRegisterLoader(
            registers: [fileRegister],
            missingReferences: [fileRegister.id: missing],
            healthResults: [fileRegister.id: false]
        )

        let expected = try await production.loadRegisters(ids: [fileRegister.id])
        let actual = try await local.loadRegisters(ids: [fileRegister.id])
        #expect(actual.map(\.presentation.missingReferences) == [missing])
        #expect(
            actual.map(\.presentation.missingReferences)
                == expected.map(\.presentation.missingReferences)
        )
        #expect(await production.canCommit(fileRegister) == false)
        #expect(await local.canCommit(fileRegister) == false)

        await local.setMissingReferences([], for: fileRegister.id)
        await local.setHealth(true, for: fileRegister.id)
        #expect(await local.canCommit(fileRegister))
    }

    @Test func localAdapterSupportsDeterministicCancellationAndGateHooks() async throws {
        let id = UUID()
        let snapshot = RegisterSnapshot(
            id: id,
            registerBinID: historyID,
            kind: .text,
            text: "Gated",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let viewportGate = RegisterLoadGate()
        let healthGate = RegisterLoadGate()
        let loader = LocalRegisterLoader(
            registers: [snapshot],
            onRequest: { request in
                switch request {
                case .loadRegisters:
                    await viewportGate.hold()
                case .canCommit:
                    await healthGate.hold()
                case .summaries, .sourceApps, .loadSnapshot:
                    break
                }
            }
        )

        let viewportTask = Task {
            try await loader.loadRegisters(ids: [id])
        }
        await viewportGate.waitUntilHeld()
        viewportTask.cancel()
        await viewportGate.release()
        await #expect(throws: CancellationError.self) {
            try await viewportTask.value
        }

        let healthTask = Task {
            await loader.canCommit(snapshot)
        }
        await healthGate.waitUntilHeld()
        healthTask.cancel()
        await healthGate.release()
        #expect(await healthTask.value == false)
    }

    @Test func localAdapterMatchesProductionMultiRegisterBinSearchOrder() async throws {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .red, at: base)
        let boardB = try store.createRegisterBin(name: "B", color: .blue, at: base)
        let entries: [(String, UUID, TimeInterval)] = [
            ("Feedback", historyID, 10),
            ("Feedback A tie", boardA.id, 20),
            ("Feedback B tie", boardB.id, 20),
            ("Feedback B newest", boardB.id, 30),
            ("Unrelated", boardA.id, 40),
        ]
        for (text, boardID, time) in entries {
            let date = base.addingTimeInterval(time)
            _ = try save(
                RegisterSnapshot(
                    id: UUID(),
                    registerBinID: boardID,
                    kind: .text,
                    text: text,
                    sourceAppName: "Notes",
                    isSyncEligible: true,
                    captureTime: date,
                    entryTime: date,
                    updatedAt: date
                ),
                in: store
            )
        }
        let snapshots = try store.registers()
        let production = SwiftDataRegisterLoader(container: store.container)
        let local = LocalRegisterLoader(registers: snapshots)
        let scope = [historyID, boardA.id, boardB.id]

        for query in ["", "feedback", "FEEDBACK", "missing"] {
            let expected = try await production.summaries(
                onRegisterBins: scope,
                matching: query
            )
            let actual = try await local.summaries(
                onRegisterBins: scope,
                matching: query
            )
            #expect(actual == expected)
        }
        let subset = [boardA.id, boardB.id]
        #expect(
            try await local.summaries(onRegisterBins: subset, matching: "feedback")
                == (try await production.summaries(onRegisterBins: subset, matching: "feedback"))
        )
    }

    @Test func previewFixturesLoadWithoutSwiftDataContainer() async throws {
        let loader = LocalRegisterLoader.preview()
        let summaries = try await loader.summaries(
            onRegisterBin: RegisterBinIdentifiers.clipboardHistory,
            matching: ""
        )
        #expect(summaries.active.count == 3)
        let loaded = try await loader.loadRegisters(ids: summaries.active.map(\.id))
        #expect(loaded.count == 3)
        #expect(loaded.allSatisfy { $0.snapshot.text != nil })
    }

    @Test func localAdapterMatchesProductionFilteredSearchAndSourceApps() async throws {
        let store = try makeStore()
        let boardA = try store.createRegisterBin(name: "A", color: .red, at: base)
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
        source.sourceAppFilterIDs = [SourceAppFilterID(bundleID: nil, sourceAppName: "Safari")]
        filterVariants.append(source)

        var date = SearchFilters(registerBinIDs: Set(scope))
        date.dateFilter = .today
        filterVariants.append(date)

        var combined = SearchFilters(registerBinIDs: Set(scope))
        combined.kinds = [.link]
        combined.sourceAppFilterIDs = [
            SourceAppFilterID(bundleID: "com.apple.Safari", sourceAppName: "Safari")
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
