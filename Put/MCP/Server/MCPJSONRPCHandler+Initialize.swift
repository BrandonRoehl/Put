import Foundation

extension MCPJSONRPCHandler {
	func initialize(params: MCPJSONValue?) throws -> MCPJSONValue {
		let object = try paramsObject(params, required: false)
		let requestedVersion: String?
		if let value = object?["protocolVersion"] {
			guard let string = value.stringValue else {
				throw JSONRPCError(
					code: .invalidParams,
					message: "protocolVersion must be a string"
				)
			}
			requestedVersion = string
		} else {
			requestedVersion = nil
		}
		return .object([
			"protocolVersion": .string(
				MCPProtocolVersion.negotiated(requested: requestedVersion)
			),
			"capabilities": .object([
				"tools": .object(["listChanged": .bool(false)])
			]),
			"serverInfo": .object([
				"name": .string("put"),
				"version": .string(appVersion),
			]),
			"instructions": .string(
				"Search, read, and list Put's accessible clipboard Registers and Bins, "
					+ "create Bins, and move accessible Registers between accessible "
					+ "Bins. Locked Bins are hidden. Image and file bytes are "
					+ "never returned."
			),
		])
	}

	func paramsObject(
		_ params: MCPJSONValue?,
		required: Bool
	) throws -> [String: MCPJSONValue]? {
		guard let params else {
			if required {
				throw JSONRPCError(
					code: .invalidParams,
					message: "params is required"
				)
			}
			return nil
		}
		guard let object = params.objectValue else {
			throw JSONRPCError(
				code: .invalidParams,
				message: "params must be an object"
			)
		}
		return object
	}
}
