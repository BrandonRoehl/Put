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
