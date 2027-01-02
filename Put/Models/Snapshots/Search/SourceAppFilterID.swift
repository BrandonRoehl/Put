import Foundation

/// Stable identity for a Source app filter value.
///
/// A Register's Source app is identified by its bundle identifier when present,
/// otherwise by a stable fallback derived from the displayed app name. Registers
/// without either value have no identity and never match an active Source app
/// filter.
nonisolated struct SourceAppFilterID: Hashable, Sendable {
	private enum Storage: Hashable, Sendable {
		case bundleIdentifier(String)
		case displayName(String)
		case invalid
	}

	private let storage: Storage

	init(bundleID: String) {
		self.storage = .bundleIdentifier(Self.trimmed(bundleID))
	}

	init(displayName: String) {
		self.storage = .displayName(Self.trimmed(displayName))
	}

	/// Builds a filter identity for a Source app value. An invalid identity is
	/// never produced by `resolve`, so it cannot match a real Register.
	init(bundleID: String?, sourceAppName: String?) {
		if let bundle = bundleID.map(Self.trimmed), !bundle.isEmpty {
			self.storage = .bundleIdentifier(bundle)
		} else if let name = sourceAppName.map(Self.trimmed), !name.isEmpty {
			self.storage = .displayName(name)
		} else {
			self.storage = .invalid
		}
	}

	/// Resolves the filter identity for a Register's optional Source app fields.
	static func resolve(
		bundleID: String?,
		sourceAppName: String?
	) -> SourceAppFilterID? {
		let id = SourceAppFilterID(
			bundleID: bundleID,
			sourceAppName: sourceAppName
		)
		return id.isValid ? id : nil
	}

	var isValid: Bool {
		if case .invalid = storage { return false }
		return true
	}

	/// The bundle identifier when this identity came from one.
	var bundleIdentifier: String? {
		if case .bundleIdentifier(let bundleID) = storage { return bundleID }
		return nil
	}

	/// The display-name fallback when this identity came from a Source app name.
	var fallbackDisplayName: String? {
		if case .displayName(let name) = storage { return name }
		return nil
	}

	/// Stable string encoding suitable for persistence or diagnostics.
	var rawValue: String {
		switch storage {
		case .bundleIdentifier(let bundleID):
			bundleID
		case .displayName(let name):
			"source-app-name:\(name)"
		case .invalid:
			""
		}
	}

	private static func trimmed(_ value: String) -> String {
		value.trimmingCharacters(in: .whitespacesAndNewlines)
	}
}
