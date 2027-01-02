import AppKit
import Carbon
import Foundation

extension ShortcutsSettingsModel {
	func beginRecording(for action: HotKeyAction) {
		recordingState.begin(for: action)
		hotKeyMessage = nil
	}

	func cancelRecording() {
		recordingState.cancel()
	}

	func handleRecordedKey(
		keyCode: UInt16,
		modifierFlags: NSEvent.ModifierFlags
	) {
		guard let action = recordingAction else { return }
		if Int(keyCode) == kVK_Escape {
			cancelRecording()
			return
		}
		switch ShortcutValidation.candidate(
			keyCode: keyCode,
			modifierFlags: modifierFlags
		) {
		case .failure(let rejection):
			finishRecording(message: rejection.message)
		case .success(let binding):
			if let duplicate = ShortcutValidation.duplicate(
				of: binding,
				for: action,
				in: bindings
			) {
				finishRecording(
					message: ShortcutRejection.duplicate(duplicate).message
				)
				return
			}
			accept(binding, for: action)
		}
	}

	func clearBinding(for action: HotKeyAction) {
		recordingState.cancel()
		if shortcuts.clear(action) {
			bindings[action] = nil
			hotKeyMessage = nil
		} else {
			hotKeyMessage = ShortcutRejection.saveFailed.message
		}
	}

	private func accept(_ binding: HotKeyBinding, for action: HotKeyAction) {
		if let rejection = shortcuts.apply(binding, for: action) {
			finishRecording(message: rejection.message)
		} else {
			bindings[action] = binding
			finishRecording(message: nil)
		}
	}

	private func finishRecording(message: String?) {
		recordingState.finish()
		hotKeyMessage = message
	}
}
