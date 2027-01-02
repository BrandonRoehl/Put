import Foundation

extension MCPJSONRPCHandler {
	func callTool(params: MCPJSONValue?) async throws -> MCPJSONValue {
		let object = try paramsObject(params, required: true) ?? [:]
		guard let name = object["name"]?.stringValue, !name.isEmpty else {
			throw JSONRPCError(
				code: .invalidParams,
				message: "name is required"
			)
		}
		let arguments: [String: MCPJSONValue]
		if let rawArguments = object["arguments"] {
			guard let argumentsObject = rawArguments.objectValue else {
				throw JSONRPCError(
					code: .invalidParams,
					message: "arguments must be an object"
				)
			}
			arguments = argumentsObject
		} else {
			arguments = [:]
		}
		do {
			let payload = try await toolService.callTool(
				name: name,
				arguments: arguments
			)
			return try successToolResult(payload)
		} catch let error as MCPToolServiceError {
			switch error {
			case .invalidParams(let message):
				throw JSONRPCError(code: .invalidParams, message: message)
			case .toolError(let message):
				return errorToolResult(message)
			}
		} catch {
			return errorToolResult("Storage failure")
		}
	}

	private func successToolResult(_ payload: MCPJSONValue) throws
		-> MCPJSONValue
	{
		let encoded = try MCPJSONCoding.encode(payload)
		let text = String(decoding: encoded, as: UTF8.self)
		return .object([
			"content": .array([
				.object([
					"type": .string("text"),
					"text": .string(text),
				])
			]),
			"structuredContent": payload,
			"isError": .bool(false),
		])
	}

	private func errorToolResult(_ message: String) -> MCPJSONValue {
		.object([
			"content": .array([
				.object([
					"type": .string("text"),
					"text": .string(message),
				])
			]),
			"isError": .bool(true),
		])
	}
}
