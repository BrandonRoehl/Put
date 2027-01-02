import AppKit
import Carbon
import Foundation
import Observation

/// Testable model driving the Settings → Shortcuts tab and live global shortcut registration.
@Observable
final class ShortcutsSettingsModel {
	var bindings: [HotKeyAction: HotKeyBinding] = [:]
	private(set) var quickPasteModifier: PlainTextModifier = .command
	private(set) var plainTextModifier: PlainTextModifier = .shift
	var recordingState = ShortcutRecordingState()
	var hotKeyMessage: String?
	private(set) var modifierMessage: String?

	@ObservationIgnored private let store: any PutStore
	@ObservationIgnored let shortcuts: ShortcutHotKeyRegistrar
	@ObservationIgnored private let onQuickPasteModifierChange:
		(PlainTextModifier) -> Void
	@ObservationIgnored private let onPlainTextModifierChange:
		(PlainTextModifier) -> Void

	init(
		store: any PutStore,
		registrar: any HotKeyRegistering,
		onHotKeyAction: @escaping (HotKeyAction) -> Void,
		onQuickPasteModifierChange: @escaping (PlainTextModifier) -> Void = {
			_ in
		},
		onPlainTextModifierChange: @escaping (PlainTextModifier) -> Void = {
			_ in
		}
	) {
		self.store = store
		self.shortcuts = ShortcutHotKeyRegistrar(
			registrar: registrar,
			store: store,
			onAction: onHotKeyAction
		)
		self.onQuickPasteModifierChange = onQuickPasteModifierChange
		self.onPlainTextModifierChange = onPlainTextModifierChange

		for action in HotKeyAction.allCases {
			do {
				bindings[action] = try store.hotKeyBinding(for: action)
			} catch {
				bindings[action] = action.defaultBinding
			}
		}
		quickPasteModifier = (try? store.quickPasteModifier()) ?? .command
		plainTextModifier = (try? store.plainTextModifier()) ?? .shift
		shortcuts.registerPersistedBindings()
	}

	var recordingAction: HotKeyAction? {
		recordingState.recordingAction
	}

	var rows: [ShortcutRowModel] {
		HotKeyAction.allCases.map { action in
			let isRecording = recordingAction == action
			return ShortcutRowModel(
				action: action,
				title: action.displayName,
				value: isRecording
					? ShortcutsPresentation.recordingPrompt
					: displayValue(for: action),
				isRecording: isRecording,
				isBound: bindings[action] != nil,
				canRestoreDefault: bindings[action] != action.defaultBinding
			)
		}
	}

	var modifierOptions: [PlainTextModifier] {
		PlainTextModifier.pickerOptions
	}

	func displayValue(for action: HotKeyAction) -> String {
		bindings[action]?.displayString ?? ShortcutsPresentation.unboundValue
	}

	func setQuickPasteModifier(_ modifier: PlainTextModifier) {
		guard modifier != plainTextModifier else {
			modifierMessage = ShortcutsPresentation.modifierConflictMessage
			return
		}
		do {
			try store.setQuickPasteModifier(modifier)
		} catch {
			modifierMessage = ShortcutRejection.saveFailed.message
			return
		}
		quickPasteModifier = modifier
		modifierMessage = nil
		onQuickPasteModifierChange(modifier)
	}

	func setPlainTextModifier(_ modifier: PlainTextModifier) {
		guard modifier != quickPasteModifier else {
			modifierMessage = ShortcutsPresentation.modifierConflictMessage
			return
		}
		do {
			try store.setPlainTextModifier(modifier)
		} catch {
			modifierMessage = ShortcutRejection.saveFailed.message
			return
		}
		plainTextModifier = modifier
		modifierMessage = nil
		onPlainTextModifierChange(modifier)
	}
}
