import Foundation

extension MCPJSONRPCHandler {
	/// Returns a JSON-RPC response, or nil for a JSON-RPC notification.
	func process(_ value: MCPJSONValue) async -> MCPJSONValue? {
		guard let object = value.objectValue else {
			return errorResponse(
				id: .null,
				code: .invalidRequest,
				message: "Invalid Request"
			)
		}
		let hasID = object.keys.contains("id")
		let method = object["method"]?.stringValue
		if !hasID, let method, !method.isEmpty {
			// Notifications (including notifications/initialized) never receive a response.
			return nil
		}
		let id: MCPJSONValue
		if hasID {
			guard let candidate = object["id"], isValidID(candidate) else {
				return errorResponse(
					id: .null,
					code: .invalidRequest,
					message: "Invalid Request"
				)
			}
			id = candidate
		} else {
			id = .null
		}
		guard object["jsonrpc"]?.stringValue == "2.0",
			let method,
			!method.isEmpty
		else {
			return errorResponse(
				id: id,
				code: .invalidRequest,
				message: "Invalid Request"
			)
		}

		do {
			let result = try await dispatch(
				method: method,
				params: object["params"]
			)
			return .object([
				"jsonrpc": .string("2.0"),
				"id": id,
				"result": result,
			])
		} catch let error as JSONRPCError {
			return errorResponse(
				id: id,
				code: error.code,
				message: error.message
			)
		} catch {
			return errorResponse(
				id: id,
				code: .internalError,
				message: "Internal error"
			)
		}
	}

	private func dispatch(method: String, params: MCPJSONValue?) async throws
		-> MCPJSONValue
	{
		switch method {
		case "initialize":
			return try initialize(params: params)
		case "notifications/initialized":
			return .object([:])
		case "ping":
			return .object([:])
		case "tools/list":
			_ = try paramsObject(params, required: false)
			return .object([
				"tools": .array(toolService.toolDefinitions.map(\.jsonValue))
			])
		case "tools/call":
			return try await callTool(params: params)
		default:
			throw JSONRPCError(
				code: .methodNotFound,
				message: "Method not found"
			)
		}
	}

	private func isValidID(_ value: MCPJSONValue) -> Bool {
		switch value {
		case .null, .string, .integer, .number:
			return true
		case .bool, .array, .object:
			return false
		}
	}

	func jsonResponse(_ value: MCPJSONValue, status: Int)
		-> MCPHTTPResponse
	{
		MCPHTTPResponse.json(value, status: status)
	}

	func errorResponse(
		id: MCPJSONValue,
		code: MCPJSONRPCErrorCode,
		message: String
	) -> MCPJSONValue {
		.object([
			"jsonrpc": .string("2.0"),
			"id": id,
			"error": .object([
				"code": .integer(code.rawValue),
				"message": .string(message),
			]),
		])
	}
}
