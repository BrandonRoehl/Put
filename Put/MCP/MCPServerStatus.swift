nonisolated enum MCPServerStatus: Equatable, Sendable {
	case off
	case running(port: Int)
	case portUnavailable
	case failed

	var label: String {
		switch self {
		case .off:
			"Off"
		case .running(let port):
			"Running at http://127.0.0.1:\(port)/mcp"
		case .portUnavailable:
			"Port unavailable"
		case .failed:
			"Server failed"
		}
	}

	var isError: Bool {
		self == .portUnavailable || self == .failed
	}
}
