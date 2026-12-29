import AppKit
import Carbon

/// A held modifier used for Plain Text Mode or Quick Paste.
struct PlainTextModifier: Equatable, Sendable {
    var flags: NSEvent.ModifierFlags
    var displayGlyph: String

    nonisolated static let shift = PlainTextModifier(flags: .shift, displayGlyph: "⇧")
    nonisolated static let command = PlainTextModifier(flags: .command, displayGlyph: "⌘")
    nonisolated static let option = PlainTextModifier(flags: .option, displayGlyph: "⌥")
    nonisolated static let control = PlainTextModifier(flags: .control, displayGlyph: "⌃")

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
}
