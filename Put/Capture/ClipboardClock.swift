import Foundation

/// Injectable clock for the clipboard polling loop and capture timestamps.
protocol ClipboardClock: AnyObject {
    func now() -> Date
    func sleep(for duration: Duration) async throws
}

final class SystemClipboardClock: ClipboardClock {
    func now() -> Date {
        Date()
    }

    func sleep(for duration: Duration) async throws {
        try await Task.sleep(for: duration)
    }
}
