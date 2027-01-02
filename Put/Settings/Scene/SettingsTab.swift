import Foundation

/// The native Settings tabs; titles and symbols label the native Settings tabs.
enum SettingsTab: String, CaseIterable, Identifiable, Sendable {
	case general
	case shortcuts
	case rules
	case sync
	case mcp
	#if PUT_SPARKLE_SUPPORTED
		case updates
	#endif

	var id: String { rawValue }

	static func resolve(rawValue: String) -> SettingsTab {
		SettingsTab(rawValue: rawValue) ?? .general
	}

	var title: String {
		switch self {
		case .general: "General"
		case .shortcuts: "Shortcuts"
		case .rules: "Rules"
		case .sync: "Sync"
		case .mcp: "MCP"
		#if PUT_SPARKLE_SUPPORTED
			case .updates: "Updates"
		#endif
		}
	}

	var symbolName: String {
		switch self {
		case .general: "gearshape"
		case .shortcuts: "keyboard"
		case .rules: "checklist"
		case .sync: "icloud"
		case .mcp: "network"
		#if PUT_SPARKLE_SUPPORTED
			case .updates: "arrow.triangle.2.circlepath"
		#endif
		}
	}
}

/// Active Sync tab presentation constants; only truthful automatic status is shown.
struct SyncSettingsPresentation: Equatable, Sendable {
	static let sectionTitle = "iCloud Sync"
	static let title = "Enable iCloud Sync"
	static let statusTitle = "Status"
	static let caption =
		"Clipboard History, custom Bins, text, rich text, and link Registers, and "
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
	static let confirmTitle = "Clear Clipboard History"
	static let cancelTitle = "Cancel"
	static let retryTitle = "Retry"
	static let dismissTitle = "Dismiss"
	static let failureMessage =
		"Clipboard History wasn't cleared. Nothing was deleted. Try again."

	static func message(syncEnabled: Bool) -> String {
		if syncEnabled {
			return
				"Clipboard History Registers are removed on this Mac. "
				+ "Sync-eligible Registers are also removed from other Macs. "
				+ "Local-only Registers on other Macs are not removed. "
				+ "Custom Bins are untouched."
		}
		return
			"Clipboard History Registers are removed on this Mac only. "
			+ "Nothing is removed from other Macs. "
			+ "Custom Bins are untouched."
	}
}

/// Explicit outcome for clearing Clipboard History, distinguishing empty success from failure.
enum ClearClipboardHistoryOutcome: Equatable, Sendable {
	case cleared(Int)
	case failed
}
