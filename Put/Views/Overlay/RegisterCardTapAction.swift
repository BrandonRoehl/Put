import AppKit

/// What an unmodified or modifier-click on a Register card should do.
enum RegisterCardTapAction: Equatable {
    case select
    case commit
    case toggleSelection
    case extendSelection

    static func action(for modifierFlags: NSEvent.ModifierFlags) -> RegisterCardTapAction? {
        if modifierFlags.contains(.command) {
            return .toggleSelection
        }
        if modifierFlags.contains(.shift) {
            return .extendSelection
        }
        if modifierFlags.intersection([.option, .control]).isEmpty {
            return .select
        }
        return nil
    }

    /// Only a plain, unmodified double click commits the clicked Register.
    static func doubleClickCommits(for modifierFlags: NSEvent.ModifierFlags) -> Bool {
        modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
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

/// Selection and ordered action target for a Register card context menu.
///
/// Right-clicking an unselected card selects only that card; right-clicking a
/// selected card preserves the whole selection.
nonisolated struct RegisterCardContextMenuTarget: Equatable, Sendable {
    let selection: RegisterSelection
    let orderedRegisterIDs: [UUID]

    var isBulk: Bool {
        selection.selectedIDs.count > 1
    }

    static func resolve(
        registerID: UUID,
        selection: RegisterSelection,
        visibleIDs: [UUID]
    ) -> RegisterCardContextMenuTarget {
        guard visibleIDs.contains(registerID) else {
            return RegisterCardContextMenuTarget(
                selection: selection,
                orderedRegisterIDs: selection.orderedSelectedIDs(in: visibleIDs)
            )
        }
        var resolved = selection
        if resolved.isSelected(registerID) {
            resolved.focusPreservingSelection(registerID)
        } else {
            resolved.selectOnly(registerID)
        }
        return RegisterCardContextMenuTarget(
            selection: resolved,
            orderedRegisterIDs: resolved.orderedSelectedIDs(in: visibleIDs)
        )
    }
}
