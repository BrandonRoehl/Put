import Foundation

@testable import Put

@MainActor
final class FakePasteboardAccessProvider: PasteboardAccessProviding {
    var status: PasteboardAccessStatus
    private(set) var reads = 0

    init(status: PasteboardAccessStatus = .notRequestedYet) {
        self.status = status
    }

    var accessStatus: PasteboardAccessStatus {
        reads += 1
        return status
    }
}

@MainActor
final class YieldingClipboardClock: ClipboardClock {
    var nowDate = CaptureTestSupport.baseTime
    private(set) var sleeps: [Duration] = []

    func now() -> Date {
        nowDate
    }

    func sleep(for duration: Duration) async throws {
        sleeps.append(duration)
        await Task.yield()
    }
}

@MainActor
final class PasteboardSettingsOpenRecorder {
    private(set) var callCount = 0

    func record() {
        callCount += 1
    }
}
