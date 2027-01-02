import Foundation

@testable import Put

final class FakeHotKeyRegistrar: HotKeyRegistering {
	struct Registration: Equatable {
		var id: UInt32
		var binding: HotKeyBinding
	}

	private(set) var registrations: [Registration] = []
	private(set) var actions: [UInt32: () -> Void] = [:]
	private(set) var unregisteredIDs: [UInt32] = []
	var succeeds = true

	@discardableResult
	func register(
		binding: HotKeyBinding,
		id: UInt32,
		action: @escaping () -> Void
	) -> Bool {
		guard succeeds else { return false }
		registrations.append(Registration(id: id, binding: binding))
		actions[id] = action
		return true
	}

	func unregister(id: UInt32) {
		unregisteredIDs.append(id)
		actions[id] = nil
	}

	func fire(id: UInt32) {
		actions[id]?()
	}
}
