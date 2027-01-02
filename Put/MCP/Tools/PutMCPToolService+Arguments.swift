import Foundation

extension PutMCPToolService {
	func rejectUnexpectedArguments(
		_ arguments: [String: MCPJSONValue],
		allowed: Set<String>
	) throws {
		if let unexpected = arguments.keys.filter({ !allowed.contains($0) })
			.sorted().first
		{
			throw MCPToolServiceError.invalidParams(
				"Unexpected argument: \(unexpected)"
			)
		}
	}

	func stringArgument(
		_ name: String,
		in arguments: [String: MCPJSONValue]
	) throws -> String? {
		guard let value = arguments[name] else { return nil }
		guard let string = value.stringValue else {
			throw MCPToolServiceError.invalidParams("\(name) must be a string")
		}
		return string
	}

	func requiredStringArgument(
		_ name: String,
		in arguments: [String: MCPJSONValue]
	) throws -> String {
		guard let value = arguments[name] else {
			throw MCPToolServiceError.invalidParams("\(name) is required")
		}
		guard let string = value.stringValue else {
			throw MCPToolServiceError.invalidParams("\(name) must be a string")
		}
		return string
	}

	func uuidArgument(
		_ name: String,
		in arguments: [String: MCPJSONValue]
	) throws -> UUID? {
		guard let value = arguments[name] else { return nil }
		guard let string = value.stringValue,
			let uuid = UUID(uuidString: string)
		else {
			throw MCPToolServiceError.invalidParams(
				"\(name) must be a valid UUID"
			)
		}
		return uuid
	}

	func requiredUUIDArgument(
		_ name: String,
		in arguments: [String: MCPJSONValue]
	) throws -> UUID {
		guard let value = arguments[name] else {
			throw MCPToolServiceError.invalidParams("\(name) is required")
		}
		guard let string = value.stringValue,
			let uuid = UUID(uuidString: string)
		else {
			throw MCPToolServiceError.invalidParams(
				"\(name) must be a valid UUID"
			)
		}
		return uuid
	}

	func paletteArgument(
		in arguments: [String: MCPJSONValue]
	) throws -> RegisterBinPalette {
		guard let value = arguments["color"] else {
			return RegisterBinRules.defaultColor
		}
		guard let string = value.stringValue,
			let color = RegisterBinPalette(rawValue: string)
		else {
			throw MCPToolServiceError.invalidParams(
				"color must be one of: \(Self.paletteValues)"
			)
		}
		return color
	}

	private static var paletteValues: String {
		RegisterBinPalette.allCases.map(\.rawValue).joined(separator: ", ")
	}

	func kindArgument(
		in arguments: [String: MCPJSONValue]
	) throws -> RegisterKind? {
		guard let value = arguments["kind"] else { return nil }
		guard let string = value.stringValue,
			let kind = RegisterKind(rawValue: string)
		else {
			throw MCPToolServiceError.invalidParams(
				"kind must be one of: text, richText, link, image, files"
			)
		}
		return kind
	}

	func limitArgument(
		in arguments: [String: MCPJSONValue]
	) throws -> Int {
		guard let value = arguments["limit"] else { return 20 }
		guard let limit = value.intValue else {
			throw MCPToolServiceError.invalidParams(
				"limit must be an integer between 1 and 100"
			)
		}
		guard (1...100).contains(limit) else {
			throw MCPToolServiceError.invalidParams(
				"limit must be between 1 and 100"
			)
		}
		return limit
	}
}
