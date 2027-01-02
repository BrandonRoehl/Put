import Foundation

@testable import Put

final class FakeClipboardClock: ClipboardClock {
	var nowDate = CaptureTestSupport.baseTime
	private(set) var sleeps: [Duration] = []

	func now() -> Date {
		nowDate
	}

	func sleep(for duration: Duration) async throws {
		sleeps.append(duration)
	}
}
