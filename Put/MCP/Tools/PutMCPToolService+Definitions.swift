import Foundation

extension PutMCPToolService {
	static let listRegisterBinsDefinition = MCPToolDefinition(
		name: MCPToolNames.listRegisterBins,
		description: "List accessible Bins in Bin order with Register counts.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([:]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"registerBins": .object([
					"type": .string("array"),
					"items": PutMCPToolService.registerBinSummarySchema(),
				])
			]),
			"required": .array([.string("registerBins")]),
		])
	)

	static let searchRegistersDefinition = MCPToolDefinition(
		name: MCPToolNames.searchRegisters,
		description:
			"Search accessible Registers across Bins using Put's searchable-text rules. "
			+ "Returns summaries newest-entered first and never returns image or file bytes.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"query": .object([
					"type": .string("string"),
					"description": .string(
						"Case- and diacritic-insensitive substring to match; empty matches all."
					),
					"default": .string(""),
				]),
				"register_bin_id": .object([
					"type": .string("string"),
					"format": .string("uuid"),
					"description": .string(
						"Optional accessible Bin UUID filter."
					),
				]),
				"kind": .object([
					"type": .string("string"),
					"enum": .array(
						RegisterKind.allCases.map { .string($0.rawValue) }
					),
					"description": .string("Optional Register kind filter."),
				]),
				"limit": .object([
					"type": .string("integer"),
					"minimum": .integer(1),
					"maximum": .integer(100),
					"default": .integer(20),
					"description": .string(
						"Maximum number of summaries to return."
					),
				]),
			]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: PutMCPToolService.registerListOutputSchema()
	)

	static let getRegisterDefinition = MCPToolDefinition(
		name: MCPToolNames.getRegister,
		description:
			"Read one accessible Register's full text and metadata without image or file bytes.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"id": .object([
					"type": .string("string"),
					"format": .string("uuid"),
					"description": .string(
						"UUID of the accessible Register to read."
					),
				])
			]),
			"required": .array([.string("id")]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"id": .object(["type": .string("string")]),
				"kind": .object([
					"type": .string("string"),
					"enum": .array(
						RegisterKind.allCases.map { .string($0.rawValue) }
					),
				]),
				"text": .object(["type": .string("string")]),
				"urls": .object([
					"type": .string("array"),
					"items": .object(["type": .string("string")]),
				]),
				"file_names": .object([
					"type": .string("array"),
					"items": .object(["type": .string("string")]),
				]),
				"source_app": .object([
					"type": .string("object"),
					"properties": .object([
						"bundle_id": .object([
							"type": .array([.string("string"), .string("null")])
						]),
						"name": .object([
							"type": .array([.string("string"), .string("null")])
						]),
					]),
					"required": .array([.string("bundle_id"), .string("name")]),
				]),
				"registerBin": PutMCPToolService.registerBinSummarySchema(),
				"capture_time": .object([
					"type": .array([.string("string"), .string("null")])
				]),
				"entry_time": .object([
					"type": .array([.string("string"), .string("null")])
				]),
				"is_local_only": .object(["type": .string("boolean")]),
				"has_image_data": .object(["type": .string("boolean")]),
				"has_file_data": .object(["type": .string("boolean")]),
			]),
			"required": .array([
				.string("id"), .string("kind"), .string("text"),
				.string("urls"),
				.string("file_names"), .string("source_app"),
				.string("registerBin"),
				.string("capture_time"), .string("entry_time"),
				.string("is_local_only"),
				.string("has_image_data"), .string("has_file_data"),
			]),
		])
	)

	static let listRecentRegistersDefinition = MCPToolDefinition(
		name: MCPToolNames.listRecentRegisters,
		description:
			"List accessible Registers newest-entered first with optional Bin, kind, "
			+ "and limit filters. Never returns image or file bytes.",
		inputSchema: .object([
			"type": .string("object"),
			"properties": .object([
				"register_bin_id": .object([
					"type": .string("string"),
					"format": .string("uuid"),
					"description": .string(
						"Optional accessible Bin UUID filter."
					),
				]),
				"kind": .object([
					"type": .string("string"),
					"enum": .array(
						RegisterKind.allCases.map { .string($0.rawValue) }
					),
					"description": .string("Optional Register kind filter."),
				]),
				"limit": .object([
					"type": .string("integer"),
					"minimum": .integer(1),
					"maximum": .integer(100),
					"default": .integer(20),
					"description": .string(
						"Maximum number of summaries to return."
					),
				]),
			]),
			"additionalProperties": .bool(false),
		]),
		outputSchema: PutMCPToolService.registerListOutputSchema()
	)
}
