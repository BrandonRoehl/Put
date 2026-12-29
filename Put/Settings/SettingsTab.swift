import CoreGraphics
import Foundation

/// The four Settings tabs; titles mirror the centered window title.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
    case general
    case shortcuts
    case rules
    case sync

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .shortcuts: "Shortcuts"
        case .rules: "Rules"
        case .sync: "Sync"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .shortcuts: "keyboard"
        case .rules: "checklist"
        case .sync: "icloud"
        }
    }

    var helpText: String {
        switch self {
        case .general:
            "Configure startup, Direct Paste, file storage, sound effects, menu bar visibility, "
                + "history capacity, Clear Clipboard History, and privacy."
        case .shortcuts:
            "Record global shortcuts for Activate Put and Putboard cycling, clear bindings, and "
                + "choose the Quick Paste and Plain Text Mode modifiers."
        case .rules:
            "Control capture rules for confidential data, automatically generated content, "
                + "and excluded applications."
        case .sync:
            "Enable iCloud Sync to sync Clipboard History, custom Putboards, sync-eligible "
                + "Registers, and History capacity across your Macs. Images, files, and other "
                + "settings stay on this device."
        }
    }
}

/// Shared Settings window chrome constants.
enum SettingsChrome {
    static let contentSize = CGSize(width: 660, height: 500)
    static let defaultTab = SettingsTab.general
    static let helpButtonAccessibilityLabel = "About this tab"
}

/// Active Sync tab presentation constants; only truthful automatic status is shown.
struct SyncSettingsPresentation: Equatable, Sendable {
    static let title = "Enable iCloud Sync"
    static let statusTitle = "Status"
    static let caption =
        "Clipboard History, custom Putboards, text, rich text, and link Registers, and "
        + "History capacity sync with iCloud. Images, files, and other settings stay on "
        + "this device."
    static let defaultIsEnabled = false
    static let showsAutomaticStatus = true
    static let showsSynchronizeNow = false
    static let showsLastSync = false
    static let showsTransferProgress = false
    static let showsConflictPrompt = false
}

/// Copy and confirmation constants for Clear Clipboard History.
enum ClearClipboardHistoryCopy {
    static let buttonTitle = "Clear Clipboard History"
    static let title = "Clear Clipboard History?"
    static let message =
        "Only this device's Clipboard History Registers will be removed. "
        + "Custom Putboards are untouched."
    static let confirmTitle = "Clear Clipboard History"
    static let cancelTitle = "Cancel"
}
