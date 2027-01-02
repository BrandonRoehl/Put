import Foundation

extension ShortcutsSettingsModel {
	var canRestoreDefaultBindings: Bool {
		HotKeyAction.allCases.contains { bindings[$0] != $0.defaultBinding }
	}

	func restoreDefaultBinding(for action: HotKeyAction) {
		recordingState.cancel()
		hotKeyMessage = restoreDefaults(for: [action])?.message
	}

	func restoreDefaultBindings() {
		recordingState.cancel()
		hotKeyMessage = restoreDefaults(for: HotKeyAction.allCases)?.message
	}

	/// Restores the default binding for each action in `actions`. A live shortcut that
	/// holds one of those defaults is released first, so swapped shortcuts can be restored.
	/// Returns nil when every change applied, or the rejection after rolling back.
	private func restoreDefaults(for actions: [HotKeyAction])
		-> ShortcutRejection?
	{
		let changed = actions.filter { bindings[$0] != $0.defaultBinding }
		guard !changed.isEmpty else { return nil }

		let targetDefaults = Set(changed.map(\.defaultBinding))
		var changes: [HotKeyAction: BindingChange] = [:]
		for action in changed {
			changes[action] = .set(action.defaultBinding)
		}
		// Restoring one row can take a default another row holds; clear that row.
		for action in HotKeyAction.allCases where !changed.contains(action) {
			if let binding = bindings[action], targetDefaults.contains(binding)
			{
				changes[action] = .clear
			}
		}
		return applyBindingChanges(changes)
	}

	private enum BindingChange {
		case set(HotKeyBinding)
		case clear
	}

	/// Applies binding and clear changes to registration, persistence, and model state as
	/// one transaction. Live registrations that block a new binding are released first.
	/// A failed change rolls everything back to the previous state.
	private func applyBindingChanges(
		_ changes: [HotKeyAction: BindingChange]
	) -> ShortcutRejection? {
		let touched = HotKeyAction.allCases.filter { changes[$0] != nil }
		guard !touched.isEmpty else { return nil }

		let previousBindings = bindings
		let previousActive = shortcuts.activeBindings
		let newBindings = Set(
			changes.values.compactMap { change -> HotKeyBinding? in
				guard case .set(let binding) = change else { return nil }
				return binding
			}
		)

		var released: [HotKeyAction] = []
		for action in HotKeyAction.allCases {
			guard let active = shortcuts.activeBindings[action],
				newBindings.contains(active)
			else { continue }
			shortcuts.unregister(action)
			released.append(action)
		}

		var applied: [HotKeyAction] = []
		var failure: ShortcutRejection?
		for action in touched {
			guard let change = changes[action] else { continue }
			switch change {
			case .set(let binding):
				if let rejection = shortcuts.apply(binding, for: action) {
					failure = rejection
				} else {
					bindings[action] = binding
					applied.append(action)
				}
			case .clear:
				if shortcuts.clear(action) {
					bindings[action] = nil
					applied.append(action)
				} else {
					failure = .saveFailed
				}
			}
			if failure != nil { break }
		}

		guard let failure else { return nil }
		rollBack(
			applied: applied,
			released: released,
			previousBindings: previousBindings,
			previousActive: previousActive
		)
		return failure
	}

	private func rollBack(
		applied: [HotKeyAction],
		released: [HotKeyAction],
		previousBindings: [HotKeyAction: HotKeyBinding],
		previousActive: [HotKeyAction: HotKeyBinding]
	) {
		for action in applied.reversed() {
			if let previous = previousBindings[action] {
				if shortcuts.apply(previous, for: action) == nil {
					bindings[action] = previous
				}
			} else if shortcuts.clear(action) {
				bindings[action] = nil
			}
		}
		for action in released {
			guard let previous = previousActive[action] else { continue }
			_ = shortcuts.register(previous, for: action)
		}
	}
}
