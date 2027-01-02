import AppIntents
import Foundation

/// Stable App Entity representation of a Register. Exposes readable metadata and
/// never binary image/file payloads. Locked RegisterBin Registers never resolve.
struct RegisterEntity: AppEntity {
	static let typeDisplayRepresentation = TypeDisplayRepresentation(
		name: "Register"
	)
	static let defaultQuery = RegisterEntityQuery()

	let id: UUID

	@Property(title: "Kind")
	var kind: RegisterKindOption

	@Property(title: "Summary")
	var summary: String

	@Property(title: "Source App")
	var sourceAppName: String?

	@Property(title: "Bin")
	var registerBinName: String

	@Property(title: "Captured")
	var captureTime: Date?

	@Property(title: "Entered")
	var entryTime: Date?

	init(register: RegisterSnapshot, registerBin: RegisterBinSnapshot) {
		self.id = register.id
		self.kind = RegisterKindOption(kind: register.kind)
		self.summary = Self.summaryText(for: register)
		self.sourceAppName = register.sourceAppName
		self.registerBinName = registerBin.name
		self.captureTime = register.captureTime
		self.entryTime = register.entryTime
	}

	var displayRepresentation: DisplayRepresentation {
		DisplayRepresentation(
			title: "\(kind.displayName) · \(Self.displaySnippet(summary))",
			subtitle: "\(registerBinName)",
			image: .init(systemName: kind.symbolName)
		)
	}

	nonisolated static func summaryText(for register: RegisterSnapshot)
		-> String
	{
		if let text = register.text, let summary = compactSummary(text) {
			return summary
		}
		if let text = register.capturedSnapshot?.plainTextProjection,
			let summary = compactSummary(text)
		{
			return summary
		}
		let names = register.fileDisplayNames
		if !names.isEmpty,
			let summary = compactSummary(names.joined(separator: ", "))
		{
			return summary
		}
		switch register.kind {
		case .text: return "Text"
		case .richText: return "Rich Text"
		case .link: return "Link"
		case .image: return "Image"
		case .files: return "Files"
		}
	}

	/// Stop as soon as another non-whitespace character would exceed the preview.
	nonisolated static func compactSummary(_ text: String) -> String? {
		var result = ""
		var length = 0
		var space = false
		for character in text {
			if character.isWhitespace {
				space = length > 0
				continue
			}
			if space {
				guard length < 160 else { return result + "…" }
				result.append(" ")
				length += 1
				space = false
			}
			guard length < 160 else { return result + "…" }
			result.append(character)
			length += 1
		}
		return result.isEmpty ? nil : result
	}

	private static let displaySnippetLimit = 80

	private static func displaySnippet(_ summary: String) -> String {
		guard summary.count > displaySnippetLimit else { return summary }
		return String(summary.prefix(displaySnippetLimit)) + "…"
	}
}
