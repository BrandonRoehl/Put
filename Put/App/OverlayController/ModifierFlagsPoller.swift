import Foundation

/// Polls the current modifier state on the main actor while active.
@MainActor
final class ModifierFlagsPoller {
    static let interval: Duration = .milliseconds(16)

    private let clock: any ClipboardClock
    private var task: Task<Void, Never>?

    init(clock: (any ClipboardClock)? = nil) {
        self.clock = clock ?? SystemClipboardClock()
    }

    func start(_ update: @escaping @MainActor () -> Void) {
        stop()
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                do {
                    try await self.clock.sleep(for: Self.interval)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                update()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
