nonisolated struct MCPToolDefinition: Equatable, Sendable {
	let name: String
	let description: String
	let inputSchema: MCPJSONValue
	let outputSchema: MCPJSONValue?

	var jsonValue: MCPJSONValue {
		var object: [String: MCPJSONValue] = [
			"name": .string(name),
			"description": .string(description),
			"inputSchema": inputSchema,
		]
		if let outputSchema {
			object["outputSchema"] = outputSchema
		}
		return .object(object)
	}
}
