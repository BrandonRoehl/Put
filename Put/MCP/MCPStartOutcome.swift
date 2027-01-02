nonisolated enum MCPStartOutcome: Sendable {
	case connected(boundPort: UInt16)
	case unavailable
	case failed
	case cancelled
}
