import Foundation

@testable import Put

final class OneShotClipboardClock: ClipboardClock {
	var nowDate = CaptureTestSupport.baseTime
	private(set) var sleeps: [Duration] = []
	var suspendAfter = 2

	func now() -> Date {
		nowDate
	}

	func sleep(for duration: Duration) async throws {
		sleeps.append(duration)
		if sleeps.count >= suspendAfter {
			try await Task.sleep(for: .seconds(30))
		}
	}
}
