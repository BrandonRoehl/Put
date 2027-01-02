import Foundation

@testable import Put

final class NoticeRecorder {
	private(set) var specs: [ToastSpec] = []

	func record(_ spec: ToastSpec) {
		specs.append(spec)
	}
}
