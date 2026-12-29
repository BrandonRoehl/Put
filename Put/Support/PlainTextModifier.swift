import AppKit

/// A held modifier that switches a commit to the plain-text projection.
struct PlainTextModifier: Equatable, Sendable {
    var flags: NSEvent.ModifierFlags
    var displayGlyph: String

    nonisolated static let shift = PlainTextModifier(flags: .shift, displayGlyph: "⇧")

    func isHeld(in currentFlags: NSEvent.ModifierFlags) -> Bool {
        guard !flags.isEmpty else { return false }
        return currentFlags.intersection(flags) == flags
    }
}
