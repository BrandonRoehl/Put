import Foundation

@testable import Put

final class FakeToastPresenter: ToastPresenting {
	private(set) var specs: [ToastSpec] = []
	var onShow: ((ToastSpec) -> Void)?

	func show(_ spec: ToastSpec) {
		specs.append(spec)
		onShow?(spec)
	}
}
