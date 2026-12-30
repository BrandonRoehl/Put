import AppKit
import Carbon
import Foundation
import Observation

/// Testable model driving the Settings → Shortcuts tab and live global shortcut registration.
@Observable
final class ShortcutsSettingsModel {
    private(set) var bindings: [HotKeyAction: HotKeyBinding] = [:]
    private(set) var quickPasteModifier: PlainTextModifier = .command
    private(set) var plainTextModifier: PlainTextModifier = .shift
    private(set) var recordingState = ShortcutRecordingState()
    private(set) var hotKeyMessage: String?
    private(set) var modifierMessage: String?

    @ObservationIgnored private let store: any PutStore
    @ObservationIgnored private let shortcuts: ShortcutHotKeyRegistrar
    @ObservationIgnored private let onQuickPasteModifierChange: (PlainTextModifier) -> Void
    @ObservationIgnored private let onPlainTextModifierChange: (PlainTextModifier) -> Void

    init(
        store: any PutStore,
        registrar: any HotKeyRegistering,
        onHotKeyAction: @escaping (HotKeyAction) -> Void,
        onQuickPasteModifierChange: @escaping (PlainTextModifier) -> Void = { _ in },
        onPlainTextModifierChange: @escaping (PlainTextModifier) -> Void = { _ in }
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

    func beginRecording(for action: HotKeyAction) {
        recordingState.begin(for: action)
        hotKeyMessage = nil
    }

    func cancelRecording() {
        recordingState.cancel()
    }

    func handleRecordedKey(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) {
        guard let action = recordingAction else { return }
        if Int(keyCode) == kVK_Escape {
            cancelRecording()
            return
        }
        switch ShortcutValidation.candidate(keyCode: keyCode, modifierFlags: modifierFlags) {
        case .failure(let rejection):
            finishRecording(message: rejection.message)
        case .success(let binding):
            if let duplicate = ShortcutValidation.duplicate(
                of: binding,
                for: action,
                in: bindings
            ) {
                finishRecording(message: ShortcutRejection.duplicate(duplicate).message)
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

    var canRestoreDefaultBindings: Bool {
        HotKeyAction.allCases.contains { bindings[$0] != $0.defaultBinding }
    }

    func restoreDefaultBinding(for action: HotKeyAction) {
        recordingState.cancel()
        let defaultBinding = action.defaultBinding
        guard bindings[action] != defaultBinding else { return }
        if shortcuts.apply(defaultBinding, for: action) {
            bindings[action] = defaultBinding
            hotKeyMessage = nil
        } else {
            hotKeyMessage = ShortcutRejection.unavailable.message
        }
    }

    func restoreDefaultBindings() {
        recordingState.cancel()
        var didFail = false
        for action in HotKeyAction.allCases {
            let defaultBinding = action.defaultBinding
            guard bindings[action] != defaultBinding else { continue }
            if shortcuts.apply(defaultBinding, for: action) {
                bindings[action] = defaultBinding
            } else {
                didFail = true
            }
        }
        hotKeyMessage = didFail ? ShortcutRejection.unavailable.message : nil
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

    private func accept(_ binding: HotKeyBinding, for action: HotKeyAction) {
        if shortcuts.apply(binding, for: action) {
            bindings[action] = binding
            finishRecording(message: nil)
        } else {
            finishRecording(message: ShortcutRejection.unavailable.message)
        }
    }

    private func finishRecording(message: String?) {
        recordingState.finish()
        hotKeyMessage = message
    }
}
