import Foundation
import SwiftData

@testable import Put

nonisolated enum InjectedBackfillError: Error, Equatable {
    case failed
}

nonisolated final class OneShotBackfillFailure: @unchecked Sendable {
    private let lock = NSLock()
    private var remainingFailures: Int

    init(remainingFailures: Int = 1) {
        self.remainingFailures = remainingFailures
    }

    func takeFailure() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard remainingFailures > 0 else { return false }
        remainingFailures -= 1
        return true
    }
}

nonisolated final class RegisterFetchRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [RegisterFetchObservation] = []

    func record(_ observation: RegisterFetchObservation) {
        lock.lock()
        recorded.append(observation)
        lock.unlock()
    }

    var observations: [RegisterFetchObservation] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func observations(for purpose: RegisterFetchPurpose) -> [RegisterFetchObservation] {
        observations.filter { $0.purpose == purpose }
    }
}

nonisolated final class BackfillBatchRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [SearchTextBackfillBatch] = []

    func record(_ batch: SearchTextBackfillBatch) {
        lock.lock()
        recorded.append(batch)
        lock.unlock()
    }

    var batches: [SearchTextBackfillBatch] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }
}

/// Deterministic suspension point for a backfill batch observer.
actor BackfillGate {
    private var shouldPause: Bool
    private var entered = false
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private var releaseWaiter: CheckedContinuation<Void, Error>?
    private var cancelled = false

    init(pauseOnce: Bool = true) {
        self.shouldPause = pauseOnce
    }

    func pause() async throws {
        if !shouldPause { return }
        shouldPause = false
        entered = true
        enteredWaiter?.resume()
        enteredWaiter = nil
        if Task.isCancelled {
            throw CancellationError()
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled || cancelled {
                    continuation.resume(throwing: CancellationError())
                } else {
                    releaseWaiter = continuation
                }
            }
        } onCancel: {
            Task { await self.cancel() }
        }
    }

    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { continuation in
            if entered {
                continuation.resume()
            } else {
                enteredWaiter = continuation
            }
        }
    }

    func release() {
        releaseWaiter?.resume(returning: ())
        releaseWaiter = nil
    }

    private func cancel() {
        cancelled = true
        releaseWaiter?.resume(throwing: CancellationError())
        releaseWaiter = nil
    }
}

enum SearchBackfillFixtures {
    static let historyID = RegisterBinIdentifiers.clipboardHistory

    static func insertLegacy(
        into store: SwiftDataPutStore,
        id: UUID = UUID(),
        registerBinID: UUID? = nil,
        text: String,
        sourceAppName: String? = nil,
        entryTime: Date,
        snapshot: PasteboardSnapshot? = nil,
        searchableText: String? = nil
    ) throws {
        let payload = try JSONEncoder().encode(snapshot ?? .plainText(text))
        store.context.insert(
            Register(
                id: id,
                registerBinID: registerBinID ?? historyID,
                kindRawValue: RegisterKind.text.rawValue,
                text: text,
                sourceAppName: sourceAppName,
                snapshotPayload: payload,
                searchableText: searchableText,
                isSyncEligible: true,
                captureTime: entryTime,
                entryTime: entryTime,
                updatedAt: entryTime
            )
        )
    }

    static func persistedRegisters(of store: SwiftDataPutStore) throws -> [(
        id: UUID, searchableText: String?
    )] {
        try ModelContext(store.container)
            .fetch(FetchDescriptor<Register>())
            .map { ($0.id, $0.searchableText) }
    }

    static func searchableTextByID(of store: SwiftDataPutStore) throws -> [UUID: String] {
        var result: [UUID: String] = [:]
        for row in try persistedRegisters(of: store) {
            if let text = row.searchableText {
                result[row.id] = text
            }
        }
        return result
    }

    static func hasCompletionMarker(in store: SwiftDataPutStore) throws -> Bool {
        try StorageFixtures.persistedSetting(
            forKey: SearchTextBackfillSettingKeys.completed,
            of: store
        ) != nil
    }
}
