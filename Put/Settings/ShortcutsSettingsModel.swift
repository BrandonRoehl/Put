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
        hotKeyMessage = restoreDefaults(for: [action])?.message
    }

    func restoreDefaultBindings() {
        recordingState.cancel()
        hotKeyMessage = restoreDefaults(for: HotKeyAction.allCases)?.message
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

    /// Restores the default binding for each action in `actions`. A live shortcut that
    /// holds one of those defaults is released first, so swapped shortcuts can be restored.
    /// Returns nil when every change applied, or the rejection after rolling back.
    private func restoreDefaults(for actions: [HotKeyAction]) -> ShortcutRejection? {
        let changed = actions.filter { bindings[$0] != $0.defaultBinding }
        guard !changed.isEmpty else { return nil }

        let targetDefaults = Set(changed.map(\.defaultBinding))
        var changes: [HotKeyAction: BindingChange] = [:]
        for action in changed {
            changes[action] = .set(action.defaultBinding)
        }
        // Restoring one row can take a default another row holds; clear that row.
        for action in HotKeyAction.allCases where !changed.contains(action) {
            if let binding = bindings[action], targetDefaults.contains(binding) {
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
