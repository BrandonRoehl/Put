nonisolated enum MCPHTTPWireError: Error {
	case invalidRequest
	case headerTooLarge
	case requestTooLarge
	case incompleteRequest
}
