import Testing

@testable import Put

/// Holds each activation wait independently so tests can complete stale work explicitly.
final class GatedDirectPasteActivationWaiter: DirectPasteActivationWaiting {
    private(set) var targets: [any FrontmostAppChecking] = []
    private var continuations: [Int: CheckedContinuation<Bool, Never>] = [:]
    private var requestObservers: [Int: [CheckedContinuation<Void, Never>]] = [:]

    func wait(for checker: any FrontmostAppChecking) async -> Bool {
        let index = targets.count
        targets.append(checker)
        return await withCheckedContinuation { continuation in
            continuations[index] = continuation
            requestObservers[index]?.forEach { $0.resume() }
            requestObservers[index] = nil
        }
    }

    func waitForRequest(_ index: Int = 0) async {
        if continuations[index] != nil { return }
        await withCheckedContinuation { continuation in
            if continuations[index] != nil {
                continuation.resume()
            } else {
                requestObservers[index, default: []].append(continuation)
            }
        }
    }

    func finish(_ index: Int = 0, becameFrontmost: Bool) {
        guard let continuation = continuations.removeValue(forKey: index) else {
            Issue.record("No activation waiter is pending at index \(index)")
            return
        }
        continuation.resume(returning: becameFrontmost)
    }
}
