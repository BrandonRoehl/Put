import Foundation
import SwiftData
import Testing

@testable import Put

private final class CancellingFileReferenceChecker: MissingReferenceChecking, @unchecked Sendable {
    // NSLock guards call count and cancellation target across test tasks.
    private let lock = NSLock()
    private var count = 0
    private let cancelOnCall: Int?

    init(cancelOnCall: Int? = nil) {
        self.cancelOnCall = cancelOnCall
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func missingReferences(for register: RegisterSnapshot) -> [MissingFileReference] {
        lock.lock()
        count += 1
        let shouldCancel = cancelOnCall == count
        lock.unlock()
        if shouldCancel {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        return []
    }
}

private nonisolated final class PresentationBuilderRecorder: @unchecked Sendable {
    // NSLock guards call count; RegisterCardPresentationBuilder is immutable-use.
    private let lock = NSLock()
    private var count = 0
    private let cancelOnCall: Int?

    init(cancelOnCall: Int? = nil) {
        self.cancelOnCall = cancelOnCall
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    @Sendable func build(
        register: RegisterSnapshot,
        missingReferences: [MissingFileReference]
    ) -> LoadedRegister {
        lock.lock()
        count += 1
        let shouldCancel = cancelOnCall == count
        lock.unlock()
        if shouldCancel {
            withUnsafeCurrentTask { $0?.cancel() }
        }
        return RegisterCardPresentationBuilder.make(
            register: register,
            missingReferences: missingReferences
        )
    }
}

struct SwiftDataRegisterLoaderCancellationTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func saveText(_ text: String, time: TimeInterval, in store: SwiftDataPutStore) throws
        -> RegisterSnapshot
    {
        let date = base.addingTimeInterval(time)
        let snapshot = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(snapshot)
        return snapshot
    }

    @Test func cancelledBeforeActorEntrySkipsBackfillAndRegisterReads() async throws {
        let store = try makeStore()
        let legacyID = UUID()
        let snapshot = PasteboardSnapshot.plainText("Legacy Cancelled")
        store.context.insert(
            Register(
                id: legacyID,
                registerBinID: historyID,
                kindRawValue: RegisterKind.text.rawValue,
                text: "Legacy Cancelled",
                snapshotPayload: try JSONEncoder().encode(snapshot),
                searchableText: nil,
                isSyncEligible: true,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            )
        )
        try store.context.save()
        let register = try saveText("Visible", time: 2, in: store)
        let checker = CancellingFileReferenceChecker()
        let recorder = PresentationBuilderRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker,
            makePresentation: recorder.build
        )

        let summaryGate = RegisterLoadGate()
        let summaryTask = Task {
            await summaryGate.hold()
            return try await loader.summaries(onRegisterBin: historyID, matching: "")
        }
        await summaryGate.waitUntilHeld()
        summaryTask.cancel()
        await summaryGate.release()
        await #expect(throws: CancellationError.self) {
            _ = try await summaryTask.value
        }

        let batchGate = RegisterLoadGate()
        let batchTask = Task {
            await batchGate.hold()
            return try await loader.loadRegisters(ids: [register.id])
        }
        await batchGate.waitUntilHeld()
        batchTask.cancel()
        await batchGate.release()
        await #expect(throws: CancellationError.self) {
            _ = try await batchTask.value
        }

        #expect(try store.fetchRegister(id: legacyID)?.searchableText == nil)
        #expect(checker.callCount == 0)
        #expect(recorder.callCount == 0)
    }

    @Test func cancelledBetweenSummaryIdentityAndSearchFetchesSkipsSecondFetch() async throws {
        let store = try makeStore()
        _ = try saveText("Needle One", time: 3, in: store)
        _ = try saveText("Needle Two", time: 2, in: store)
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { observation in
                fetches.record(observation)
                if case .summaries(let query) = observation.purpose, query == "needle" {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        )

        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.summaries(onRegisterBin: historyID, matching: "needle")
            }.value
        }
        let searches = fetches.observations.filter {
            if case .summaries(let query) = $0.purpose { return query == "needle" }
            return false
        }
        #expect(searches.count == 1)
        #expect(searches.first?.properties == ["id", "entryTime"])
    }

    @Test func cancelledBeforeActorEntrySkipsNonemptySearchAndMigration() async throws {
        let store = try makeStore()
        let legacyID = UUID()
        let snapshot = PasteboardSnapshot.plainText("Legacy Pending Search")
        store.context.insert(
            Register(
                id: legacyID,
                registerBinID: historyID,
                kindRawValue: RegisterKind.text.rawValue,
                text: "Legacy Pending Search",
                snapshotPayload: try JSONEncoder().encode(snapshot),
                searchableText: nil,
                isSyncEligible: true,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            )
        )
        try store.context.save()
        let fetches = RegisterFetchRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fetchObserver: { fetches.record($0) }
        )
        let gate = RegisterLoadGate()
        let searchTask = Task {
            await gate.hold()
            return try await loader.summaries(onRegisterBin: historyID, matching: "pending")
        }
        await gate.waitUntilHeld()
        searchTask.cancel()
        await gate.release()
        await #expect(throws: CancellationError.self) {
            _ = try await searchTask.value
        }
        #expect(fetches.observations.isEmpty)
        #expect(try store.fetchRegister(id: legacyID)?.searchableText == nil)
    }

    @Test func cancelledDuringFileCheckThrowsBeforeBuildingPresentation() async throws {
        let store = try makeStore()
        let first = try saveText("First", time: 2, in: store)
        let second = try saveText("Second", time: 1, in: store)
        let checker = CancellingFileReferenceChecker(cancelOnCall: 1)
        let recorder = PresentationBuilderRecorder()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker,
            makePresentation: recorder.build
        )

        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.loadRegisters(ids: [first.id, second.id])
            }.value
        }
        #expect(checker.callCount == 1)
        #expect(recorder.callCount == 0)

        let singleChecker = CancellingFileReferenceChecker(cancelOnCall: 1)
        let singleRecorder = PresentationBuilderRecorder()
        let singleLoader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: singleChecker,
            makePresentation: singleRecorder.build
        )
        let snapshot = try #require(
            try await Task {
                try await singleLoader.loadSnapshot(id: first.id)
            }.value
        )
        #expect(snapshot.id == first.id)
        #expect(singleChecker.callCount == 0)
        #expect(singleRecorder.callCount == 0)
    }

    @Test func cancelledDuringPresentationChecksBeforeSchedulingMoreAndDiscardsResults()
        async throws
    {
        let store = try makeStore()
        var registers: [RegisterSnapshot] = []
        for index in 0..<8 {
            registers.append(
                try saveText("Item \(index)", time: Double(index), in: store)
            )
        }
        let checker = CancellingFileReferenceChecker()
        let recorder = PresentationBuilderRecorder(cancelOnCall: 1)
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker,
            makePresentation: recorder.build
        )

        await #expect(throws: CancellationError.self) {
            _ = try await Task {
                try await loader.loadRegisters(ids: registers.map(\.id))
            }.value
        }
        // All snapshots and file checks complete serially before any presentation
        // child starts; self-cancellation then discards the partial batch instead
        // of returning results.
        #expect(checker.callCount == registers.count)
        #expect(recorder.callCount >= 1)
    }

    @Test func cancelledDuringCommitFileCheckRefusesCommit() async throws {
        let store = try makeStore()
        let register = try saveText("Commit", time: 1, in: store)
        let checker = CancellingFileReferenceChecker()
        let loader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: checker
        )
        let snapshot = try #require(try await loader.loadSnapshot(id: register.id))

        let cancellingChecker = CancellingFileReferenceChecker(cancelOnCall: 1)
        let cancellingLoader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: cancellingChecker
        )
        let canCommit = await Task {
            await cancellingLoader.canCommit(snapshot)
        }.value

        #expect(!canCommit)
        #expect(cancellingChecker.callCount == 1)
    }
}
