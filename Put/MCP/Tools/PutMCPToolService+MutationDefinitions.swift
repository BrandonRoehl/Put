import Foundation

extension PutMCPToolService {
	static let createRegisterBinDefinition = MCPToolDefinition(
		name: MCPToolNames.createRegisterBin,
		description:
			"Create a custom Bin with a trimmed nonblank name and optional palette color. "
			+ "Returns the Bin summary and refreshes the overlay and Sync projection.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"name": .object([
					"type": .string("string"),
					"description": .string(
						"Bin name; surrounding whitespace is trimmed and blank is rejected."
					),
				]),
				"color": .object([
					"type": .string("string"),
					"enum": .array(
						RegisterBinPalette.allCases.map { .string($0.rawValue) }
					),
					"default": .string(RegisterBinRules.defaultColor.rawValue),
					"description": .string(
						"Optional palette color; defaults to gray."
					),
				]),
			]),
			"required": .array([.string("name")]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: PutMCPToolService.registerBinSummarySchema()
	)

	static let moveRegisterDefinition = MCPToolDefinition(
		name: MCPToolNames.moveRegister,
		description:
			"Move an accessible Register to an accessible Bin. Entry time refreshes, "
			+ "capture time is preserved, and moving to the current Bin is idempotent. "
			+ "Returns the updated Register summary and refreshes the overlay and Sync projection.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"register_id": .object([
					"type": .string("string"),
					"format": .string("uuid"),
					"description": .string(
						"UUID of the accessible Register to move."
					),
				]),
				"register_bin_id": .object([
					"type": .string("string"),
					"format": .string("uuid"),
					"description": .string(
						"UUID of the accessible destination Bin."
					),
				]),
			]),
			"required": .array([
				.string("register_id"), .string("register_bin_id"),
			]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: PutMCPToolService.registerSummarySchema()
	)
}
