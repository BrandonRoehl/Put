import Foundation

/// JSON-RPC 2.0 / MCP message handler separated from the loopback HTTP listener.
@MainActor
final class MCPJSONRPCHandler {
	let toolService: any MCPToolServicing
	let appVersion: String

	init(
		toolService: any MCPToolServicing,
		appVersion: String = MCPAppInfo.version
	) {
		self.toolService = toolService
		self.appVersion = appVersion
	}

	/// Handles one non-streaming Streamable HTTP JSON-RPC POST body.
	func handle(body: Data) async -> MCPHTTPResponse {
		let decoded: MCPJSONValue
		do {
			decoded = try MCPJSONCoding.decode(MCPJSONValue.self, from: body)
		} catch {
			return jsonResponse(
				errorResponse(
					id: .null,
					code: .parseError,
					message: "Parse error"
				),
				status: 400
			)
		}
		if case .array(let messages) = decoded {
			guard !messages.isEmpty else {
				return jsonResponse(
					errorResponse(
						id: .null,
						code: .invalidRequest,
						message: "Invalid Request"
					),
					status: 400
				)
			}
			var responses: [MCPJSONValue] = []
			for message in messages {
				if let response = await process(message) {
					responses.append(response)
				}
			}
			guard !responses.isEmpty else {
				return MCPHTTPResponse(statusCode: 202)
			}
			return jsonResponse(.array(responses), status: 200)
		}
		if let response = await process(decoded) {
			return jsonResponse(response, status: 200)
		}
		return MCPHTTPResponse(statusCode: 202)
	}
}
