import AppKit

/// What an unmodified or modifier-click on a Register card should do.
enum RegisterCardTapAction: Equatable {
    case commit
    case toggleSelection
    case extendSelection

    static func action(for modifierFlags: NSEvent.ModifierFlags) -> RegisterCardTapAction {
        if modifierFlags.contains(.command) {
            return .toggleSelection
        }
        if modifierFlags.contains(.shift) {
            return .extendSelection
        }
        return .commit
    }
}

/// Accessibility state values exposed by a Selectable Register card.
nonisolated struct RegisterCardAccessibilityState: Equatable, Sendable {
    let isSelected: Bool
    let isFocused: Bool

    var value: String {
        if isFocused {
            return "Focused"
        }
        if isSelected {
            return "Selected"
        }
        return ""
    }
}
