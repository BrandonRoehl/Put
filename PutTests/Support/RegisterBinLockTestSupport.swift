import Foundation
import Testing

@testable import Put

/// Thread-safe once-only continuation gate for deterministic fake authentication.
/// `@unchecked Sendable` invariant: `NSLock` guards the continuation and outcome.
nonisolated final class FakeUnlockContinuationGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<RegisterBinUnlockOutcome, Never>?
    private var outcome: RegisterBinUnlockOutcome?
    private var isResolved = false

    func install(_ continuation: CheckedContinuation<RegisterBinUnlockOutcome, Never>) {
        lock.lock()
        if isResolved {
            let resolvedOutcome = outcome ?? .cancelled
            lock.unlock()
            continuation.resume(returning: resolvedOutcome)
            return
        }
        self.continuation = continuation
        lock.unlock()
    }

    @discardableResult
    func resolve(_ outcome: RegisterBinUnlockOutcome) -> Bool {
        lock.lock()
        guard !isResolved else {
            lock.unlock()
            return false
        }
        isResolved = true
        self.outcome = outcome
        let continuation = continuation
        self.continuation = nil
        lock.unlock()
        continuation?.resume(returning: outcome)
        return true
    }
}

/// Fake RegisterBin unlock provider with gated, deterministic authentication outcomes.
@MainActor
final class FakeRegisterBinUnlockProvider: RegisterBinUnlockProviding {
    var unlockAvailability: RegisterBinUnlockAvailability = .available
    /// When set, `authenticate` returns immediately without waiting for `respond`.
    var immediateOutcome: RegisterBinUnlockOutcome?
    /// Simulates a provider that ignores cancellation so tests can deliver late success.
    var ignoresCancellation = false
    private(set) var requestedReasons: [String] = []
    private var pendingGate: FakeUnlockContinuationGate?
    private var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    func availability() -> RegisterBinUnlockAvailability {
        unlockAvailability
    }

    func authenticate(reason: String) async -> RegisterBinUnlockOutcome {
        requestedReasons.append(reason)
        notifyWaiters()
        if let immediateOutcome {
            return immediateOutcome
        }
        let gate = FakeUnlockContinuationGate()
        pendingGate = gate
        let cancelsAutomatically = !ignoresCancellation
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                gate.install(continuation)
            }
        } onCancel: {
            if cancelsAutomatically {
                gate.resolve(.cancelled)
            }
        }
    }

    func respond(_ outcome: RegisterBinUnlockOutcome) {
        pendingGate?.resolve(outcome)
        pendingGate = nil
    }

    func waitForRequest(count: Int = 1) async {
        if requestedReasons.count >= count { return }
        await withCheckedContinuation { continuation in
            waiters.append((count, continuation))
        }
    }

    private func notifyWaiters() {
        let current = requestedReasons.count
        var remaining: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
        for waiter in waiters {
            if current >= waiter.count {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        waiters = remaining
    }
}
