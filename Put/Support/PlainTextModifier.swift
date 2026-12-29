import AppKit
import Carbon

/// A held modifier used for Plain Text Mode or Quick Paste.
struct PlainTextModifier: Equatable, Hashable, Sendable {
    var flags: NSEvent.ModifierFlags
    var displayGlyph: String

    nonisolated static let shift = PlainTextModifier(flags: .shift, displayGlyph: "⇧")
    nonisolated static let command = PlainTextModifier(flags: .command, displayGlyph: "⌘")
    nonisolated static let option = PlainTextModifier(flags: .option, displayGlyph: "⌥")
    nonisolated static let control = PlainTextModifier(flags: .control, displayGlyph: "⌃")

    nonisolated static let pickerOptions: [PlainTextModifier] = [
        .command, .shift, .option, .control,
    ]

    func hash(into hasher: inout Hasher) {
        hasher.combine(flags.rawValue)
        hasher.combine(displayGlyph)
    }

    func isHeld(in currentFlags: NSEvent.ModifierFlags) -> Bool {
        guard !flags.isEmpty else { return false }
        return currentFlags.intersection(flags) == flags
    }

    var carbonModifierMask: UInt32 {
        var mask: UInt32 = 0
        if flags.contains(.control) { mask |= UInt32(controlKey) }
        if flags.contains(.option) { mask |= UInt32(optionKey) }
        if flags.contains(.shift) { mask |= UInt32(shiftKey) }
        if flags.contains(.command) { mask |= UInt32(cmdKey) }
        return mask
    }

    var displayName: String {
        switch displayGlyph {
        case "⌘": "Command"
        case "⇧": "Shift"
        case "⌥": "Option"
        case "⌃": "Control"
        default: "Modifier"
        }
    }

    var pickerLabel: String {
        "\(displayGlyph) \(displayName)"
    }

    var settingValue: String {
        switch displayGlyph {
        case "⌘": "command"
        case "⇧": "shift"
        case "⌥": "option"
        case "⌃": "control"
        default: "shift"
        }
    }
}

extension PlainTextModifier {
    init?(settingValue: String) {
        switch settingValue.lowercased() {
        case "command": self = .command
        case "shift": self = .shift
        case "option": self = .option
        case "control": self = .control
        default: return nil
        }
    }
}
