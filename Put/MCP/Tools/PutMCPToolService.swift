import Foundation

/// Canonical-store-backed MCP tools. No image or file bytes cross this seam.
@MainActor
final class PutMCPToolService: MCPToolServicing {
	let store: any PutStore
	let access: any RegisterBinAccessProviding
	let now: () -> Date
	private let onStoreMutated: () -> Void

	init(
		store: any PutStore,
		access: any RegisterBinAccessProviding,
		now: @escaping () -> Date = Date.init,
		onStoreMutated: @escaping () -> Void = {}
	) {
		self.store = store
		self.access = access
		self.now = now
		self.onStoreMutated = onStoreMutated
	}

	var toolDefinitions: [MCPToolDefinition] {
		[
			Self.listRegisterBinsDefinition,
			Self.searchRegistersDefinition,
			Self.getRegisterDefinition,
			Self.listRecentRegistersDefinition,
			Self.createRegisterBinDefinition,
			Self.moveRegisterDefinition,
		]
	}

	func callTool(name: String, arguments: [String: MCPJSONValue]) async throws
		-> MCPJSONValue
	{
		do {
			switch name {
			case MCPToolNames.listRegisterBins:
				return try listRegisterBins(arguments: arguments)
			case MCPToolNames.searchRegisters:
				return try await searchRegisters(arguments: arguments)
			case MCPToolNames.getRegister:
				return try getRegister(arguments: arguments)
			case MCPToolNames.listRecentRegisters:
				return try await listRecentRegisters(arguments: arguments)
			case MCPToolNames.createRegisterBin:
				return try createRegisterBin(arguments: arguments)
			case MCPToolNames.moveRegister:
				return try moveRegister(arguments: arguments)
			default:
				throw MCPToolServiceError.invalidParams("Unknown tool: \(name)")
			}
		} catch let error as MCPToolServiceError {
			throw error
		} catch {
			throw MCPToolServiceError.toolError("Storage failure")
		}
	}

	/// Runs shared overlay/Sync refresh callbacks after a successful mutation.
	func noteStoreMutated() {
		onStoreMutated()
	}
}
