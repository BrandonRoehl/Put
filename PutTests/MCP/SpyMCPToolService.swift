import Foundation
import Testing

@testable import Put

@MainActor
final class SpyMCPToolService: MCPToolServicing {
	var toolDefinitions: [MCPToolDefinition] = []
	private(set) var callCount = 0

	func callTool(
		name: String,
		arguments: [String: MCPJSONValue]
	) throws -> MCPJSONValue {
		callCount += 1
		return .object([:])
	}
}
