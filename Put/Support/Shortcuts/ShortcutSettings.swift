import Foundation

enum ShortcutSettingKeys {
    static let quickPasteModifier = "quickPasteModifier"
    static let plainTextModifier = "plainTextModifier"
}

enum ShortcutsPresentation {
    static let recordingPrompt = "Press shortcut…"
    static let unboundValue = "Not set"
    static let quickPasteDigits = "1…9"
    static let clearButtonTitle = "×"
    static let restoreDefaultButtonTitle = "↺"
    static let restoreDefaultsButtonTitle = "Restore Defaults"
    static let missingModifierMessage = "Include at least one modifier key."
    static let unavailableMessage =
        "That shortcut is unavailable. Your previous shortcut is still active."
    static let modifierConflictMessage =
        "Quick Paste and Plain Text Mode must use different modifiers."
    static let saveFailureMessage = "Could not save the shortcut setting."
    static let quickPasteSectionTitle = "Quick Paste"
    static let plainTextSectionTitle = "Plain Text Mode"
    static let globalSectionTitle = "Global Shortcuts"
    static let modifiersSectionTitle = "Modifiers"

    static func duplicateMessage(for action: HotKeyAction) -> String {
        "Already assigned to \(action.displayName)."
    }
}

struct ShortcutRowModel: Equatable, Sendable {
    let action: HotKeyAction
    let title: String
    let value: String
    let isRecording: Bool
    let isBound: Bool
    let canRestoreDefault: Bool
}

extension PutStore {
    /// Device-local Quick Paste modifier; defaults to Command.
    func quickPasteModifier() throws -> PlainTextModifier {
        guard let raw = try setting(forKey: ShortcutSettingKeys.quickPasteModifier),
            let modifier = PlainTextModifier(settingValue: raw)
        else {
            return .command
        }
        return modifier
    }

    func setQuickPasteModifier(_ modifier: PlainTextModifier) throws {
        try setSetting(modifier.settingValue, forKey: ShortcutSettingKeys.quickPasteModifier)
    }

    /// Device-local Plain Text Mode modifier; defaults to Shift.
    func plainTextModifier() throws -> PlainTextModifier {
        guard let raw = try setting(forKey: ShortcutSettingKeys.plainTextModifier),
            let modifier = PlainTextModifier(settingValue: raw)
        else {
            return .shift
        }
        return modifier
    }

    func setPlainTextModifier(_ modifier: PlainTextModifier) throws {
        try setSetting(modifier.settingValue, forKey: ShortcutSettingKeys.plainTextModifier)
    }
}
