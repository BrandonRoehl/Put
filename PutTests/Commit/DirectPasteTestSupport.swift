import Foundation
import Testing

@testable import Put

final class FakeAccessibilityTrustProvider: AccessibilityTrustProviding {
	var trusted = false
	var promptResult: Bool?
	var onPrompt: (() -> Void)?
	private(set) var isTrustedCalls = 0
	private(set) var promptCalls = 0
	private(set) var isTrustedOnMainThreads: [Bool] = []
	private(set) var promptsOnMainThreads: [Bool] = []

	func isTrusted() -> Bool {
		isTrustedCalls += 1
		isTrustedOnMainThreads.append(testIsMainThread())
		return trusted
	}

	@discardableResult
	func requestPrompt() -> Bool {
		promptCalls += 1
		promptsOnMainThreads.append(testIsMainThread())
		onPrompt?()
		return promptResult ?? trusted
	}
}

final class FakePasteKeystrokePoster: PasteKeystrokePosting {
	var result = true
	private(set) var postCount = 0
	private(set) var postsOnMainThread: [Bool] = []

	@discardableResult
	func postCommandV() -> Bool {
		postCount += 1
		postsOnMainThread.append(testIsMainThread())
		return result
	}
}

final class FakePasteClock: ClipboardClock {
	var nowDate = CaptureTestSupport.baseTime
	private(set) var sleeps: [Duration] = []

	func now() -> Date {
		nowDate
	}

	func sleep(for duration: Duration) async throws {
		sleeps.append(duration)
		let components = duration.components
		let seconds =
			Double(components.seconds)
			+ Double(components.attoseconds) / 1_000_000_000_000_000_000
		nowDate = nowDate.addingTimeInterval(seconds)
	}
}

final class FakePreviousApp: PreviousAppActivating, FrontmostAppChecking {
	var activationResult = true
	var frontmost = false
	var frontmostAfterChecks: Int?
	var onActivate: (() -> Void)?
	private(set) var activateCalls = 0
	private(set) var frontmostChecks = 0
	private(set) var activationsOnMainThread: [Bool] = []

	@discardableResult
	func activate() -> Bool {
		activateCalls += 1
		activationsOnMainThread.append(testIsMainThread())
		onActivate?()
		return activationResult
	}

	func isFrontmost() -> Bool {
		frontmostChecks += 1
		if let frontmostAfterChecks, frontmostChecks >= frontmostAfterChecks {
			return true
		}
		return frontmost
	}
}

final class OwnWriteRecorder {
	private(set) var changeCounts: [Int] = []

	func record(_ changeCount: Int) {
		changeCounts.append(changeCount)
	}
}

final class ActionRecorder {
	private(set) var callCount = 0

	func record() {
		callCount += 1
	}
}

enum DirectPasteFixture {
	static let base = CaptureTestSupport.baseTime

	static func register(
		snapshot: PasteboardSnapshot? = .plainText("Clip"),
		text: String? = "Clip",
		kind: RegisterKind = .text
	) throws -> RegisterSnapshot {
		RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: kind,
			text: text,
			snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
	}
}
