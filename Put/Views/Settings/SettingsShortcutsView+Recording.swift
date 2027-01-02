import AppKit
import SwiftUI

extension SettingsShortcutsView {
	func applyFocusDecision(
		_ decision: ShortcutRecordingState.FocusDecision
	) {
		switch decision {
		case .none:
			break
		case .clearFocus:
			recordingFocus = nil
			updateKeyMonitor(isRecording: false)
		case .startMonitoring:
			updateKeyMonitor(isRecording: true)
		case .stopMonitoring:
			updateKeyMonitor(isRecording: false)
		case .cancelRecording:
			model.cancelRecording()
			updateKeyMonitor(isRecording: false)
		}
	}

	private func updateKeyMonitor(isRecording: Bool) {
		removeKeyMonitor()
		guard isRecording else { return }
		keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) {
			event in
			guard let recordingAction = model.recordingAction,
				model.recordingState.acceptsKey(
					isFieldFocused: recordingFocus == recordingAction
				)
			else {
				return event
			}
			model.handleRecordedKey(
				keyCode: event.keyCode,
				modifierFlags: event.modifierFlags
			)
			return nil
		}
	}

	func removeKeyMonitor() {
		if let keyMonitor {
			NSEvent.removeMonitor(keyMonitor)
			self.keyMonitor = nil
		}
	}
}
