@MainActor
protocol MCPToolServicing: AnyObject {
	var toolDefinitions: [MCPToolDefinition] { get }
	func callTool(name: String, arguments: [String: MCPJSONValue]) async throws
		-> MCPJSONValue
}
