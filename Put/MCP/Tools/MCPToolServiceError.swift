nonisolated enum MCPToolServiceError: Error, Equatable, Sendable {
	case invalidParams(String)
	case toolError(String)
}
