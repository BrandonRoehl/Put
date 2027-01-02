import AppKit
import Testing

@testable import Put

func makeSpyWindow(identifier: NSUserInterfaceItemIdentifier? = nil)
	-> SpySettingsWindow
{
	let window = SpySettingsWindow(
		contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
		styleMask: [.titled],
		backing: .buffered,
		defer: false
	)
	window.identifier = identifier
	return window
}

final class FakeSettingsApplication: SettingsApplicationControlling {
	var isHidden = false
	var isActive = false
	var windows: [NSWindow] = []
	private(set) var activateCallCount = 0
	private(set) var unhideCallCount = 0

	func activate(ignoringOtherApps: Bool) {
		activateCallCount += 1
		isActive = true
	}

	func unhide(_ sender: Any?) {
		unhideCallCount += 1
		isHidden = false
	}
}

final class ScheduledWork {
	private var workItems: [@MainActor () -> Void] = []

	var pendingCount: Int {
		workItems.count
	}

	func schedule(_ work: @escaping @MainActor () -> Void) {
		workItems.append(work)
	}

	func runNext() {
		guard !workItems.isEmpty else { return }
		let work = workItems.removeFirst()
		work()
	}

	func runAll() {
		while !workItems.isEmpty {
			runNext()
		}
	}
}

final class SpySettingsWindow: NSWindow {
	private var isMiniaturizedForTesting = false
	private var isKeyWindowForTesting = false
	var isOnActiveSpaceForTesting = false
	private(set) var makeKeyAndOrderFrontCallCount = 0
	private(set) var orderFrontRegardlessCallCount = 0
	private(set) var deminiaturizeCallCount = 0

	override var isMiniaturized: Bool {
		isMiniaturizedForTesting
	}

	override var isKeyWindow: Bool {
		isKeyWindowForTesting
	}

	override var isOnActiveSpace: Bool {
		isOnActiveSpaceForTesting
	}

	func setMiniaturizedForTesting() {
		isMiniaturizedForTesting = true
		isKeyWindowForTesting = false
	}

	func setKeyWindowForTesting() {
		isKeyWindowForTesting = true
	}

	override func makeKeyAndOrderFront(_ sender: Any?) {
		makeKeyAndOrderFrontCallCount += 1
		isKeyWindowForTesting = true
	}

	override func orderFrontRegardless() {
		orderFrontRegardlessCallCount += 1
	}

	override func deminiaturize(_ sender: Any?) {
		deminiaturizeCallCount += 1
		isMiniaturizedForTesting = false
	}
}
