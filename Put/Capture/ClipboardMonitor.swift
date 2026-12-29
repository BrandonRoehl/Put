import Foundation

/// Polls pasteboard change counts on a Swift concurrency loop and captures snapshots.
@MainActor
final class ClipboardMonitor {
    static let maxReadAttempts = 5

    let pasteboard: any PasteboardAdapter
    let clock: any ClipboardClock
    let sourceAppProvider: any FrontmostAppProviding
    let processor: RegisterCaptureProcessor
    let accessProvider: (any PasteboardAccessProviding)?
    let pollInterval: Duration
    var onNotice: ((ToastSpec) -> Void)?
    var onOutcome: ((CaptureOutcome) -> Void)?

    private var lastObservedChangeCount: Int
    private var ownWriteChangeCounts: Set<Int> = []
    private var pollTask: Task<Void, Never>?

    init(
        pasteboard: any PasteboardAdapter,
        clock: any ClipboardClock,
        sourceAppProvider: any FrontmostAppProviding,
        processor: RegisterCaptureProcessor,
        accessProvider: (any PasteboardAccessProviding)? = nil,
        pollInterval: Duration = .milliseconds(400)
    ) {
        self.pasteboard = pasteboard
        self.clock = clock
        self.sourceAppProvider = sourceAppProvider
        self.processor = processor
        self.accessProvider = accessProvider
        self.pollInterval = pollInterval
        if accessProvider?.accessStatus.isRestricted == true {
            self.lastObservedChangeCount = 0
        } else {
            self.lastObservedChangeCount = pasteboard.changeCount
        }
    }

    private var isBackgroundCapturePaused: Bool {
        accessProvider?.accessStatus.isRestricted ?? false
    }

    func start() {
        guard pollTask == nil else { return }
        if !isBackgroundCapturePaused {
            lastObservedChangeCount = pasteboard.changeCount
        }
        pollTask = Task { [weak self] in
            await self?.runLoop()
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Records the exact change count produced by Put's own pasteboard write.
    func recordOwnWrite(changeCount: Int) {
        ownWriteChangeCounts = ownWriteChangeCounts.filter { $0 >= changeCount }
        ownWriteChangeCounts.insert(changeCount)
    }

    /// One poll pass; exposed for deterministic tests without real timers.
    func pollOnce() async -> CaptureOutcome? {
        guard !isBackgroundCapturePaused else {
            return .skipped(.backgroundCapturePaused)
        }
        let changeCount = pasteboard.changeCount
        guard changeCount != lastObservedChangeCount else { return nil }
        lastObservedChangeCount = changeCount

        if ownWriteChangeCounts.remove(changeCount) != nil {
            return .skipped(.ownWrite)
        }

        var snapshot: PasteboardSnapshot?
        var didRead = false
        for _ in 0..<Self.maxReadAttempts {
            let before = pasteboard.changeCount
            let read: PasteboardSnapshot?
            do {
                read = try pasteboard.readSnapshot()
            } catch {
                let after = pasteboard.changeCount
                if before != after {
                    lastObservedChangeCount = after
                    continue
                }
                return .skipped(.unreadable)
            }
            let after = pasteboard.changeCount
            if before != after {
                lastObservedChangeCount = after
                continue
            }
            snapshot = read
            didRead = true
            break
        }
        guard didRead else { return .skipped(.unstable) }
        guard let snapshot, !snapshot.isEmpty else { return .skipped(.empty) }

        let sourceApp = sourceAppProvider.frontmostApp()
        let outcome: CaptureOutcome
        do {
            outcome = try processor.process(
                snapshot: snapshot,
                sourceApp: sourceApp,
                at: clock.now()
            )
        } catch {
            return .skipped(.storageFailed)
        }
        if outcome == .skipped(.tooLarge) {
            onNotice?(ToastSpec.notice(message: CaptureNotice.tooLargeMessage))
        }
        onOutcome?(outcome)
        return outcome
    }

    private func runLoop() async {
        while !Task.isCancelled {
            do {
                try await clock.sleep(for: pollInterval)
            } catch {
                break
            }
            guard !Task.isCancelled else { break }
            _ = await pollOnce()
        }
    }
}
