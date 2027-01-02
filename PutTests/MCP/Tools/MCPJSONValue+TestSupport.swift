@testable import Put

extension MCPJSONValue {
	var boolValue: Bool? {
		guard case .bool(let value) = self else { return nil }
		return value
	}
}
