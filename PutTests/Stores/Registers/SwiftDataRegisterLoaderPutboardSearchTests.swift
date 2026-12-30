import Foundation
import Testing

@testable import Put

struct SwiftDataRegisterLoaderPutboardSearchTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = PutboardIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: base))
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
            putboardID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    @Test func crossPutboardSearchOrdersByEntryTimeThenPutboardOrderThenStableID()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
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
            onPutboards: [historyID, boardA.id, boardB.id],
            matching: "needle"
        )
        #expect(
            multi.visible.map(\.id) == [
                h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id,
            ]
        )
        #expect([h60.id, a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id].allSatisfy { id in
            multi.visible.first { $0.id == id }?.putboardID != nil
        })
        #expect(multi.active.count == 9)
        #expect(multi.active.map(\.id) == [noise.id] + multi.visible.map(\.id))

        let summaryFetches = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(summaryFetches.count == 2)
        #expect(summaryFetches.allSatisfy { $0.properties == ["id", "entryTime", "putboardID"] })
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
            onPutboards: [boardA.id, boardB.id],
            matching: "needle"
        )
        #expect(
            onlyAB.visible.map(\.id) == [
                a60.id, b60.id, aTieLow.id, aTieHigh.id, b40.id, a20.id, b20.id,
            ]
        )
        #expect(!onlyAB.visible.contains { $0.id == h60.id })

        let onlyB = try await loader.summaries(
            onPutboards: [boardB.id],
            matching: "needle"
        )
        #expect(onlyB.visible.map(\.id) == [b60.id, b40.id, b20.id])
        #expect(onlyB.visible.allSatisfy { $0.putboardID == boardB.id })

        let singleA = try await loader.summaries(
            onPutboard: boardA.id,
            matching: "needle"
        )
        #expect(
            singleA.visible.map(\.id) == [
                a60.id, aTieLow.id, aTieHigh.id, a20.id,
            ]
        )
        #expect(singleA.visible.allSatisfy { $0.putboardID == boardA.id })
    }

    @Test func multiPutboardSearchMatchesAcrossFieldsAndBackfillsLegacyRows()
        async throws
    {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
        let richData = try #require(
            RichTextCodec.encode(
                NSAttributedString(string: "Café Rich Needle"),
                type: .rtf
            )
        )
        let rich = RegisterSnapshot(
            id: UUID(),
            putboardID: boardA.id,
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
            putboardID: boardB.id,
            text: "Legacy Café Note",
            entryTime: base.addingTimeInterval(4)
        )
        try store.context.save()

        let loader = SwiftDataRegisterLoader(
            container: store.container,
            searchTextBackfillBatchSize: 2
        )
        let result = try await loader.summaries(
            onPutboards: [boardA.id, boardB.id],
            matching: "cafe"
        )
        #expect(result.visible.map(\.id) == [legacyID, rich.id, sourceNote.id])
        #expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
    }

    @Test func cancelsAfterFirstMultiPutboardFetchBeforeSearchFetch() async throws {
        let store = try makeStore()
        let boardA = try store.createPutboard(name: "A", color: .blue, at: base)
        let boardB = try store.createPutboard(name: "B", color: .green, at: base)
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
                    onPutboards: [boardA.id, boardB.id],
                    matching: "needle"
                )
            }.value
        }
        let summaryFetches = fetches.observations.filter {
            if case .summaries = $0.purpose { return true }
            return false
        }
        #expect(summaryFetches.count == 1)
        #expect(summaryFetches.first?.properties == ["id", "entryTime", "putboardID"])
    }

    @Test func emptyScopeReturnsEmptyWithoutStorageFetches() async throws {
        let store = try makeStore()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let result = try await loader.summaries(onPutboards: [], matching: "needle")
        #expect(result.active.isEmpty)
        #expect(result.visible.isEmpty)
        #expect(fetches.observations.isEmpty)
    }
}
