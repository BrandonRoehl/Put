import Foundation

nonisolated enum MCPProtocolVersion {
	static let supported = [
		"2025-11-25",
		"2025-06-18",
		"2025-03-26",
		"2024-11-05",
	]
	static let latest = supported[0]

	static func negotiated(requested: String?) -> String {
		guard let requested, supported.contains(requested) else {
			return latest
		}
		return requested
	}
}

nonisolated enum MCPJSONRPCErrorCode: Int, Sendable {
	case parseError = -32700
	case invalidRequest = -32600
	case methodNotFound = -32601
	case invalidParams = -32602
	case internalError = -32603
}

nonisolated enum MCPAppInfo {
	static var version: String {
		(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
			as? String)
			?? "1.0"
	}
}

nonisolated enum MCPToolNames {
	static let listRegisterBins = "list_register_bins"
	static let searchRegisters = "search_registers"
	static let getRegister = "get_register"
	static let listRecentRegisters = "list_recent_registers"
	static let createRegisterBin = "create_register_bin"
	static let moveRegister = "move_register"
}

nonisolated enum MCPPreviewRules {
	static let maxCharacters = 500
}

nonisolated enum MCPPresentation {
	static let sectionTitle = "MCP Server"
	static let enableTitle = "Enable MCP server"
	static let statusTitle = "Status"
	static let portTitle = "Port"
	static let portFieldLabel = "MCP port"
	static let portStepperLabel = "MCP port stepper"
	static let endpointTitle = "Endpoint"
	static let tokenTitle = "Bearer token"
	static let regenerateTokenTitle = "Regenerate Token"
	static let sampleSectionTitle = "Sample client configuration"
	static let copyEndpointTitle = "Copy Endpoint"
	static let copyTokenTitle = "Copy Token"
	static let copyConfigurationTitle = "Copy Configuration"
	static let revealTokenTitle = "Show Token"
	static let hideTokenTitle = "Hide Token"
	static let revealConfigurationTitle = "Show Configuration"
	static let hideConfigurationTitle = "Hide Configuration"
	static let retryTitle = "Retry"
	static let tokenPlaceholder = "Generated when enabled"
	static let maskedTokenPlaceholder = "••••••••••••"
	static let serverCaption =
		"The MCP server listens only on 127.0.0.1 while Put is running. "
		+ "Clients must send the bearer token on every request. "
		+ "Locked Bins are hidden, and image or file bytes are never returned."
	static let toolsCaption =
		"Tools: list_register_bins, search_registers, get_register, list_recent_registers, "
		+ "create_register_bin, and move_register. Writes use the same canonical rules as the app; "
		+ "locked Bins are hidden, and image and file bytes are never returned."
}
