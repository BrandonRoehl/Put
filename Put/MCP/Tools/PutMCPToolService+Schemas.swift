import Foundation

extension PutMCPToolService {
	static func registerBinSummarySchema() -> MCPJSONValue {
		.object([
			"type": .string("object"),
			"properties": .object([
				"id": .object(["type": .string("string")]),
				"name": .object(["type": .string("string")]),
				"color": .object(["type": .string("string")]),
				"is_clipboard_history": .object(["type": .string("boolean")]),
				"register_count": .object(["type": .string("integer")]),
			]),
			"required": .array([
				.string("id"), .string("name"), .string("color"),
				.string("is_clipboard_history"), .string("register_count"),
			]),
		])
	}

	static func registerSummarySchema() -> MCPJSONValue {
		.object([
			"type": .string("object"),
			"properties": .object([
				"id": .object(["type": .string("string")]),
				"kind": .object([
					"type": .string("string"),
					"enum": .array(
						RegisterKind.allCases.map { .string($0.rawValue) }
					),
				]),
				"text_preview": .object(["type": .string("string")]),
				"text_truncated": .object(["type": .string("boolean")]),
				"character_count": .object(["type": .string("integer")]),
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
				]),
				"registerBin": registerBinSummarySchema(),
				"capture_time": .object([
					"type": .array([.string("string"), .string("null")])
				]),
				"entry_time": .object([
					"type": .array([.string("string"), .string("null")])
				]),
			]),
			"required": .array([
				.string("id"), .string("kind"), .string("text_preview"),
				.string("text_truncated"), .string("character_count"),
				.string("source_app"), .string("registerBin"),
				.string("capture_time"), .string("entry_time"),
			]),
		])
	}

	static func registerListOutputSchema() -> MCPJSONValue {
		.object([
			"type": .string("object"),
			"properties": .object([
				"registers": .object([
					"type": .string("array"),
					"items": registerSummarySchema(),
				])
			]),
			"required": .array([.string("registers")]),
		])
	}
}
