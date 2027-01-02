import Foundation

/// One distinct Source app choice for the Search filter popover.
nonisolated struct SearchSourceAppOption: Equatable, Hashable, Identifiable,
	Sendable
{
	let id: SourceAppFilterID
	let displayName: String

	/// Merges one Register's Source app fields into an option map.
	static func merge(
		bundleID: String?,
		sourceAppName: String?,
		into namesByID: inout [SourceAppFilterID: String]
	) {
		guard
			let id = SourceAppFilterID.resolve(
				bundleID: bundleID,
				sourceAppName: sourceAppName
			)
		else { return }
		let trimmedName = sourceAppName?.trimmingCharacters(
			in: .whitespacesAndNewlines
		)
		let candidate =
			trimmedName.flatMap { $0.isEmpty ? nil : $0 }
			?? id.fallbackDisplayName
			?? id.bundleIdentifier
			?? id.rawValue
		guard !candidate.isEmpty else { return }
		if let existing = namesByID[id] {
			let existingIsRaw =
				existing == id.bundleIdentifier || existing == id.rawValue
			let candidateIsRaw =
				candidate == id.bundleIdentifier || candidate == id.rawValue
			if existingIsRaw && !candidateIsRaw {
				namesByID[id] = candidate
			} else if existingIsRaw == candidateIsRaw && candidate < existing {
				namesByID[id] = candidate
			}
		} else {
			namesByID[id] = candidate
		}
	}

	static func sorted(_ namesByID: [SourceAppFilterID: String])
		-> [SearchSourceAppOption]
	{
		namesByID.map {
			SearchSourceAppOption(id: $0.key, displayName: $0.value)
		}
		.sorted { lhs, rhs in
			let comparison = lhs.displayName.localizedCaseInsensitiveCompare(
				rhs.displayName
			)
			if comparison != .orderedSame {
				return comparison == .orderedAscending
			}
			if lhs.displayName != rhs.displayName {
				return lhs.displayName < rhs.displayName
			}
			return lhs.id.rawValue < rhs.id.rawValue
		}
	}

	static func options(from registers: [RegisterSnapshot])
		-> [SearchSourceAppOption]
	{
		var namesByID: [SourceAppFilterID: String] = [:]
		for register in registers {
			merge(
				bundleID: register.sourceAppBundleID,
				sourceAppName: register.sourceAppName,
				into: &namesByID
			)
		}
		return sorted(namesByID)
	}
}
