import Foundation

/// Non-sensitive presentation state for a Settings write that could not complete.
struct SettingsSaveFailure: Equatable, Sendable {
	enum Kind: Equatable, Sendable {
		case saveFailed
		case unsavedProtection
		case launchAtLoginRefused
		case launchAtLoginNotSaved
	}

	let kind: Kind
	let message: String
}

/// Shared user-facing explanations and labels for failed Settings writes.
enum SettingsSaveCopy {
	static let retryTitle = "Retry"
	static let rulesUnsavedMessage =
		"Couldn't save Rules changes. Protection rules stay active for this "
		+ "session until you retry."
	static let launchAtLoginRefused =
		"macOS didn't allow Put to change Launch at login. The checkbox shows "
		+ "the current system status."
	static let launchAtLoginNotSaved =
		"Launch at login changed in macOS, but Put couldn't save the preference."
	static let screenSharingHiddenUnsaved =
		"Couldn't save Show Put during screen sharing. Put stays hidden from "
		+ "screen sharing for this session, but the change isn't saved."
	static let screenSharingStillHidden =
		"Couldn't save Show Put during screen sharing. Put stays hidden from "
		+ "screen sharing for this session."

	static func preferenceNotSaved(_ label: String) -> String {
		"Couldn't save \(label). Your previous setting is still in use."
	}
}
