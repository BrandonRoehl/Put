import AppKit
import Carbon

enum ShortcutRejection: Error, Equatable, Sendable {
    case missingModifier
    case duplicate(HotKeyAction)
    case unavailable
    case saveFailed

    var message: String {
        switch self {
        case .missingModifier:
            ShortcutsPresentation.missingModifierMessage
        case .duplicate(let action):
            ShortcutsPresentation.duplicateMessage(for: action)
        case .unavailable:
            ShortcutsPresentation.unavailableMessage
        case .saveFailed:
            ShortcutsPresentation.saveFailureMessage
        }
    }
}

enum ShortcutValidation {
    static let supportedModifiers: NSEvent.ModifierFlags = [
        .command, .option, .control, .shift,
    ]

    static func candidate(
        keyCode: UInt16,
        modifierFlags: NSEvent.ModifierFlags
    ) -> Result<HotKeyBinding, ShortcutRejection> {
        let flags = modifierFlags.intersection(supportedModifiers)
        guard !flags.isEmpty else { return .failure(.missingModifier) }
        return .success(
            HotKeyBinding(
                keyCode: UInt32(keyCode),
                modifiers: carbonModifiers(for: flags)
            )
        )
    }

    static func carbonModifiers(for flags: NSEvent.ModifierFlags) -> UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        return mask
    }

    static func duplicate(
        of binding: HotKeyBinding,
        for action: HotKeyAction,
        in bindings: [HotKeyAction: HotKeyBinding]
    ) -> HotKeyAction? {
        for other in HotKeyAction.allCases where other != action {
            if bindings[other] == binding {
                return other
            }
        }
        return nil
    }
}

/// Pure recording-state transition model for the Shortcuts tab.
struct ShortcutRecordingState: Equatable, Sendable {
    private(set) var recordingAction: HotKeyAction?

    var isRecording: Bool {
        recordingAction != nil
    }

    /// True only while recording and the focused field matches the recording row.
    func acceptsKey(isFieldFocused: Bool) -> Bool {
        isRecording && isFieldFocused
    }

    mutating func begin(for action: HotKeyAction) {
        recordingAction = action
    }

    mutating func cancel() {
        recordingAction = nil
    }

    @discardableResult
    mutating func finish() -> HotKeyAction? {
        let action = recordingAction
        recordingAction = nil
        return action
    }
}
