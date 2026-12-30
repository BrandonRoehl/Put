import Foundation
import SwiftData
import Testing

@testable import Put

struct SwiftDataRegisterLoaderBackfillTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    @discardableResult
    private func seedLegacyHistory(
        in store: SwiftDataPutStore,
        count: Int,
        text: (Int) -> String,
        sourceApp: ((Int) -> String?)? = nil
    ) throws -> [UUID] {
        var ids: [UUID] = []
        for index in 0..<count {
            let id = UUID()
            ids.append(id)
            try SearchBackfillFixtures.insertLegacy(
                into: store,
                id: id,
                text: text(index),
                sourceAppName: sourceApp?(index),
                entryTime: base.addingTimeInterval(Double(index))
            )
        }
        try store.context.save()
        return ids
    }

    private func summaryObservation(
        _ observations: [RegisterFetchObservation],
        query: String
    ) -> RegisterFetchObservation? {
        observations.first {
            if case .summaries(let observedQuery) = $0.purpose {
                return observedQuery == query
            }
            return false
        }
    }

    @Test func unsearchedSummariesReturnBeforeBoundedBackfillCompletes() async throws {
        let store = try makeStore()
        let ids = try seedLegacyHistory(in: store, count: 5) { "Legacy Row \($0)" }
        let gate = BackfillGate()
        let batches = BackfillBatchRecorder()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batch in
                batches.record(batch)
                if batch.index == 1 {
                    try await gate.pause()
                }
            },
            fetchObserver: { fetches.record($0) }
        )

        let summaryTask = Task {
            try await loader.summaries(onRegisterBin: historyID, matching: "")
        }
        await gate.waitUntilEntered()
        // If unsearched summaries awaited migration, cancelling while the gate is
        // held would surface CancellationError instead of an ordered identity list.
        summaryTask.cancel()
        let summaries = try await summaryTask.value

        #expect(summaries.active.map(\.id) == Array(ids.reversed()))
        #expect(summaries.visible == summaries.active)
        #expect(batches.batches.map(\.registerIDs.count) == [2])
        #expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
        let pausedRows = try SearchBackfillFixtures.persistedRegisters(of: store)
        #expect(pausedRows.filter { $0.searchableText == nil }.count == 3)
        let unsearchedFetch = try #require(
            summaryObservation(fetches.observations, query: "")
        )
        #expect(unsearchedFetch.properties == ["id", "entryTime"])
        #expect(unsearchedFetch.properties?.contains("searchableText") == false)
        #expect(unsearchedFetch.properties?.contains("snapshotPayload") == false)

        await gate.release()
        let completed = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy row 4"
        )
        #expect(completed.visible.map(\.id) == [ids[4]])
        #expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        #expect(
            try SearchBackfillFixtures.persistedRegisters(of: store)
                .allSatisfy { $0.searchableText != nil }
        )
    }

    @Test func backfillUsesBoundedSavedBatchesAndCompletesOnlyAfterAllRowsSucceed()
        async throws
    {
        let store = try makeStore()
        let ids = try seedLegacyHistory(in: store, count: 5) { "Legacy Row \($0)" }
        let batches = BackfillBatchRecorder()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batches.record($0) },
            fetchObserver: { fetches.record($0) }
        )

        let result = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy row 3"
        )

        #expect(result.active.map(\.id) == Array(ids.reversed()))
        #expect(result.visible.map(\.id) == [ids[3]])
        #expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
        #expect(Set(batches.batches.flatMap(\.registerIDs)) == Set(ids))
        let batchFetches = fetches.observations(for: .backfillBatch)
        #expect(!batchFetches.isEmpty)
        #expect(batchFetches.allSatisfy { $0.fetchLimit == 2 })
        #expect(batchFetches.allSatisfy { $0.resultCount <= 2 })
        #expect(batchFetches.map(\.resultCount) == [2, 2, 1, 0])
        #expect(
            batchFetches.allSatisfy { observation in
                observation.properties?.contains("snapshotPayload") == true
                    && observation.properties?.contains("localMetadataPayload") == true
                    && observation.properties?.contains("localPayload") == false
            }
        )
        let searchedFetch = try #require(
            summaryObservation(fetches.observations, query: "legacy row 3")
        )
        #expect(searchedFetch.properties == ["id", "entryTime"])
        let searchedFetches = fetches.observations.filter {
            if case .summaries(let query) = $0.purpose {
                return query == "legacy row 3"
            }
            return false
        }
        #expect(searchedFetches.allSatisfy { $0.properties == ["id", "entryTime"] })
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        #expect(
            try SearchBackfillFixtures.persistedRegisters(of: store)
                .allSatisfy { $0.searchableText != nil }
        )

        let completedBatchCount = batches.batches.count
        let completedFetchCount = batchFetches.count
        _ = try await loader.summaries(onRegisterBin: historyID, matching: "")
        _ = try await loader.summaries(onRegisterBin: historyID, matching: "legacy row 3")
        #expect(batches.batches.count == completedBatchCount)
        #expect(fetches.observations(for: .backfillBatch).count == completedFetchCount)

        let secondFetches = RegisterFetchRecorder()
        let secondLoader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            fetchObserver: { secondFetches.record($0) }
        )
        let secondResult = try await secondLoader.summaries(
            onRegisterBin: historyID,
            matching: "legacy row 3"
        )
        #expect(secondResult.visible.map(\.id) == [ids[3]])
        #expect(secondFetches.observations(for: .backfillBatch).isEmpty)
    }

    @Test func searchDuringMigrationWaitsForRemainingLegacyRowsAndPreservesMatching()
        async throws
    {
        let store = try makeStore()
        let otherBoard = try store.createRegisterBin(name: "Other", color: .blue, at: base)
        let legacyIDs = try seedLegacyHistory(in: store, count: 5) { index in
            index == 0 ? "Café Legacy First" : "Cafe Legacy \(index)"
        }
        let otherID = UUID()
        try SearchBackfillFixtures.insertLegacy(
            into: store,
            id: otherID,
            registerBinID: otherBoard.id,
            text: "Other Board Café Legacy",
            entryTime: base.addingTimeInterval(20),
            searchableText: nil
        )
        try store.context.save()
        let currentID = UUID()
        try store.saveRegister(
            RegisterSnapshot(
                id: currentID,
                registerBinID: historyID,
                kind: .text,
                text: "CAFÉ Current",
                sourceAppName: "Notes",
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(10),
                entryTime: base.addingTimeInterval(10),
                updatedAt: base.addingTimeInterval(10)
            )
        )

        let gate = BackfillGate()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batch in
                if batch.index == 1 {
                    try await gate.pause()
                }
            }
        )
        let searchTask = Task {
            try await loader.summaries(onRegisterBin: historyID, matching: "cafe")
        }
        await gate.waitUntilEntered()
        await gate.release()
        let result = try await searchTask.value

        #expect(
            result.visible.map(\.id) == [currentID] + Array(legacyIDs.reversed())
        )
        #expect(result.active.map(\.id) == [currentID] + Array(legacyIDs.reversed()))
        #expect(!result.visible.contains { $0.id == otherID })
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
    }

    @Test func cancelledBackfillStopsBetweenBatchesAndResumesWithoutCorruptingSavedRows()
        async throws
    {
        let store = try makeStore()
        let ids = try seedLegacyHistory(in: store, count: 5) { "Legacy Row \($0)" }
        let gate = BackfillGate()
        let batches = BackfillBatchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batch in
                batches.record(batch)
                if batch.index == 1 {
                    try await gate.pause()
                }
            }
        )

        let searchTask = Task {
            try await loader.summaries(onRegisterBin: historyID, matching: "legacy")
        }
        await gate.waitUntilEntered()
        searchTask.cancel()
        var cancellation: Error?
        do {
            _ = try await searchTask.value
        } catch {
            cancellation = error
        }
        #expect(cancellation is CancellationError)
        #expect(batches.batches.map(\.registerIDs.count) == [2])
        #expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
        let cancelledRows = try SearchBackfillFixtures.persistedRegisters(of: store)
        #expect(cancelledRows.filter { $0.searchableText != nil }.count == 2)
        #expect(cancelledRows.filter { $0.searchableText == nil }.count == 3)
        let savedBefore = try SearchBackfillFixtures.searchableTextByID(of: store)

        let resumed = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy"
        )
        #expect(resumed.visible.map(\.id) == Array(ids.reversed()))
        #expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        let savedAfter = try SearchBackfillFixtures.searchableTextByID(of: store)
        for id in savedBefore.keys {
            #expect(savedAfter[id] == savedBefore[id])
        }
        #expect(savedAfter.count == ids.count)
    }

    @Test func failedBackfillDoesNotMarkCompleteAndResumesFromSavedBatches() async throws {
        let store = try makeStore()
        let ids = try seedLegacyHistory(in: store, count: 5) { "Legacy Row \($0)" }
        let failure = OneShotBackfillFailure()
        let batches = BackfillBatchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batch in
                batches.record(batch)
                if failure.takeFailure() {
                    throw InjectedBackfillError.failed
                }
            }
        )

        var caught: Error?
        do {
            _ = try await loader.summaries(onRegisterBin: historyID, matching: "legacy")
        } catch {
            caught = error
        }
        #expect(caught as? InjectedBackfillError == .failed)
        #expect(batches.batches.map(\.registerIDs.count) == [2])
        #expect(!(try SearchBackfillFixtures.hasCompletionMarker(in: store)))
        let failedRows = try SearchBackfillFixtures.persistedRegisters(of: store)
        #expect(failedRows.filter { $0.searchableText != nil }.count == 2)
        #expect(failedRows.filter { $0.searchableText == nil }.count == 3)
        let savedBefore = try SearchBackfillFixtures.searchableTextByID(of: store)

        let resumed = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy"
        )
        #expect(resumed.visible.map(\.id) == Array(ids.reversed()))
        #expect(batches.batches.map(\.registerIDs.count) == [2, 2, 1])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        let savedAfter = try SearchBackfillFixtures.searchableTextByID(of: store)
        for id in savedBefore.keys {
            #expect(savedAfter[id] == savedBefore[id])
        }
        #expect(savedAfter.count == ids.count)
    }

    @Test func emptyStoreCompletesWithoutLegacyWorkAndRepeatedCallsStayStable() async throws {
        let store = try makeStore()
        let batches = BackfillBatchRecorder()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2,
            searchTextBackfillObserver: { batches.record($0) },
            fetchObserver: { fetches.record($0) }
        )

        let unsearched = try await loader.summaries(onRegisterBin: historyID, matching: "")
        #expect(unsearched.active.isEmpty)
        #expect(unsearched.visible.isEmpty)
        let searched = try await loader.summaries(onRegisterBin: historyID, matching: "missing")
        #expect(searched.active.isEmpty)
        #expect(searched.visible.isEmpty)
        #expect(batches.batches.isEmpty)
        #expect(
            fetches.observations(for: .backfillBatch)
                .allSatisfy { $0.resultCount == 0 && $0.fetchLimit == 2 }
        )
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))

        let completedFetchCount = fetches.observations(for: .backfillBatch).count
        _ = try await loader.summaries(onRegisterBin: historyID, matching: "")
        _ = try await loader.summaries(onRegisterBin: historyID, matching: "missing")
        #expect(fetches.observations(for: .backfillBatch).count == completedFetchCount)

        let reopenedFetches = RegisterFetchRecorder()
        let reopened = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { reopenedFetches.record($0) }
        )
        let reopenedResult = try await reopened.summaries(
            onRegisterBin: historyID,
            matching: "missing"
        )
        #expect(reopenedResult.active.isEmpty)
        #expect(reopenedFetches.observations(for: .backfillBatch).isEmpty)
    }

    @Test func largeLegacyStoreUsesBoundedBatchRequestsWithoutWholeStoreMaterialization()
        async throws
    {
        let store = try makeStore()
        let count = 205
        let batchSize = 25
        let ids = try seedLegacyHistory(in: store, count: count) { "Legacy Row \($0)" }
        let batches = BackfillBatchRecorder()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: batchSize,
            searchTextBackfillObserver: { batches.record($0) },
            fetchObserver: { fetches.record($0) }
        )

        let unsearched = try await loader.summaries(onRegisterBin: historyID, matching: "")
        #expect(unsearched.active.map(\.id) == Array(ids.reversed()))
        let unsearchedFetch = try #require(
            summaryObservation(fetches.observations, query: "")
        )
        #expect(unsearchedFetch.properties == ["id", "entryTime"])
        #expect(unsearchedFetch.properties?.contains("snapshotPayload") == false)

        let result = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy row 204"
        )
        #expect(result.visible.map(\.id) == [ids[204]])
        #expect(batches.batches.map(\.registerIDs.count) == Array(repeating: 25, count: 8) + [5])
        #expect(Set(batches.batches.flatMap(\.registerIDs)) == Set(ids))
        let batchFetches = fetches.observations(for: .backfillBatch)
        #expect(batchFetches.allSatisfy { $0.fetchLimit == batchSize })
        #expect(batchFetches.allSatisfy { $0.resultCount <= batchSize })
        #expect(
            batchFetches.map(\.resultCount)
                == Array(repeating: 25, count: 8) + [5, 0]
        )
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        #expect(
            try SearchBackfillFixtures.persistedRegisters(of: store)
                .allSatisfy { $0.searchableText != nil }
        )
    }

    @Test func derivedSearchableTextUsesOneDecodedSnapshotAndMetadataWithoutReDecoding()
        throws
    {
        let captured = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.url,
                    data: Data("https://example.com/Decoded-Path".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("Plain Fallback".utf8)
                ),
            ])
        ])
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "Résumé Decoded.pdf",
                    originalPath: "/tmp/Resume Decoded.pdf",
                    kind: .securityScopedBookmark(Data())
                )
            ]
        )
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .files,
            text: "Register Body",
            sourceAppName: "Notes",
            snapshotPayload: Data("not valid json".utf8),
            localMetadataPayload: Data("not valid json".utf8),
            isSyncEligible: false,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )

        let derived = register.searchableText(
            capturedSnapshot: captured,
            localMetadata: metadata
        )
        #expect(derived.contains("Register Body"))
        #expect(derived.contains("Résumé Decoded.pdf"))
        #expect(derived.contains("Notes"))
        #expect(derived.contains("https://example.com/Decoded-Path"))
        #expect(derived.contains("Plain Fallback"))

        let valid = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .files,
            text: "Register Body",
            sourceAppName: "Notes",
            snapshotPayload: try JSONEncoder().encode(captured),
            localMetadataPayload: try JSONEncoder().encode(metadata),
            isSyncEligible: false,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        #expect(valid.searchableText == derived)
    }

    @Test func backfillPreservesUnfetchedRegisterFieldsAndSnapshotFidelity() async throws {
        let store = try makeStore()
        let id = UUID()
        let snapshotData = try JSONEncoder().encode(PasteboardSnapshot.plainText("Preserved Body"))
        let localPayload = Data([0x01, 0x02, 0x03, 0x04])
        let metadata = LocalRegisterMetadata(
            storageMode: .storeCopies,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "Preserved File.txt",
                    originalPath: "/tmp/Preserved File.txt",
                    kind: .managedCopy(relativePath: "preserved.txt"),
                    managedByteCount: 4
                )
            ]
        )
        let metadataData = try JSONEncoder().encode(metadata)
        store.context.insert(
            Register(
                id: id,
                registerBinID: historyID,
                kindRawValue: RegisterKind.files.rawValue,
                text: "Preserved Body",
                sourceAppBundleID: "com.example.App",
                sourceAppName: "Preserved App",
                snapshotPayload: snapshotData,
                localPayload: localPayload,
                localMetadataPayload: metadataData,
                searchableText: nil,
                isSyncEligible: false,
                captureTime: base.addingTimeInterval(2),
                entryTime: base.addingTimeInterval(3),
                updatedAt: base.addingTimeInterval(4)
            )
        )
        try store.context.save()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2
        )

        let result = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "preserved file"
        )
        #expect(result.visible.map(\.id) == [id])

        let persisted = try #require(try store.fetchRegister(id: id))
        let persistedSnapshot = RegisterSnapshot(model: persisted)
        #expect(persistedSnapshot.kind == .files)
        #expect(persistedSnapshot.text == "Preserved Body")
        #expect(persistedSnapshot.sourceAppBundleID == "com.example.App")
        #expect(persistedSnapshot.sourceAppName == "Preserved App")
        #expect(persistedSnapshot.snapshotPayload == snapshotData)
        #expect(persistedSnapshot.localPayload == localPayload)
        #expect(persistedSnapshot.localMetadataPayload == metadataData)
        #expect(persistedSnapshot.isSyncEligible == false)
        #expect(persistedSnapshot.captureTime == base.addingTimeInterval(2))
        #expect(persistedSnapshot.entryTime == base.addingTimeInterval(3))
        #expect(persistedSnapshot.updatedAt == base.addingTimeInterval(4))
        #expect(try #require(persisted.searchableText).contains("Preserved File.txt"))
    }

    @Test func backfillLeavesCloudKitProjectionSnapshotUnchanged() async throws {
        let store = try makeStore()
        try StorageFixtures.seed(store)
        let legacyID = UUID()
        try SearchBackfillFixtures.insertLegacy(
            into: store,
            id: legacyID,
            text: "Legacy Eligible Row",
            entryTime: base.addingTimeInterval(100)
        )
        try store.context.save()
        let before = try SwiftDataPutStore(container: store.container).projectionSnapshot()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2
        )

        let result = try await loader.summaries(
            onRegisterBin: historyID,
            matching: "legacy eligible"
        )

        #expect(result.visible.map(\.id) == [legacyID])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
        let after = try SwiftDataPutStore(container: store.container).projectionSnapshot()
        #expect(after.registerBins == before.registerBins)
        #expect(after.registers == before.registers)
        #expect(after.historyCapacity == before.historyCapacity)
        #expect(after.historyCapacityUpdatedAt == before.historyCapacityUpdatedAt)
        #expect(after == before)
        let projectionRegister = try #require(
            ProjectionSchema.schema.entities.first { $0.name == "ProjectedRegister" }
        )
        #expect(projectionRegister.attributesByName["searchableText"] == nil)
    }
}
