import Foundation

/// JSON-RPC 2.0 / MCP message handler separated from the loopback HTTP listener.
@MainActor
final class MCPJSONRPCHandler {
    private let toolService: any MCPToolServicing
    private let appVersion: String

    init(toolService: any MCPToolServicing, appVersion: String = MCPAppInfo.version) {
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
                errorResponse(id: .null, code: .parseError, message: "Parse error"),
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
            guard !responses.isEmpty else { return MCPHTTPResponse(statusCode: 202) }
            return jsonResponse(.array(responses), status: 200)
        }
        if let response = await process(decoded) {
            return jsonResponse(response, status: 200)
        }
        return MCPHTTPResponse(statusCode: 202)
    }

    /// Returns a JSON-RPC response, or nil for a JSON-RPC notification.
    private func process(_ value: MCPJSONValue) async -> MCPJSONValue? {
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
            let result = try await dispatch(method: method, params: object["params"])
            return .object([
                "jsonrpc": .string("2.0"),
                "id": id,
                "result": result,
            ])
        } catch let error as JSONRPCError {
            return errorResponse(id: id, code: error.code, message: error.message)
        } catch {
            return errorResponse(
                id: id,
                code: .internalError,
                message: "Internal error"
            )
        }
    }

    private func dispatch(method: String, params: MCPJSONValue?) async throws -> MCPJSONValue {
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
            throw JSONRPCError(code: .methodNotFound, message: "Method not found")
        }
    }

    private func initialize(params: MCPJSONValue?) throws -> MCPJSONValue {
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
            "protocolVersion": .string(MCPProtocolVersion.negotiated(requested: requestedVersion)),
            "capabilities": .object([
                "tools": .object(["listChanged": .bool(false)])
            ]),
            "serverInfo": .object([
                "name": .string("put"),
                "version": .string(appVersion),
            ]),
            "instructions": .string(
                "Search, read, and list Put's accessible clipboard Registers and Putboards, "
                    + "create Putboards, and move accessible Registers between accessible "
                    + "Putboards. Locked Putboards are hidden. Image and file bytes are "
                    + "never returned."
            ),
        ])
    }

    private func callTool(params: MCPJSONValue?) async throws -> MCPJSONValue {
        let object = try paramsObject(params, required: true) ?? [:]
        guard let name = object["name"]?.stringValue, !name.isEmpty else {
            throw JSONRPCError(code: .invalidParams, message: "name is required")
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
            let payload = try await toolService.callTool(name: name, arguments: arguments)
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

    private func successToolResult(_ payload: MCPJSONValue) throws -> MCPJSONValue {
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

    private func paramsObject(
        _ params: MCPJSONValue?,
        required: Bool
    ) throws -> [String: MCPJSONValue]? {
        guard let params else {
            if required {
                throw JSONRPCError(code: .invalidParams, message: "params is required")
            }
            return nil
        }
        guard let object = params.objectValue else {
            throw JSONRPCError(code: .invalidParams, message: "params must be an object")
        }
        return object
    }

    private func isValidID(_ value: MCPJSONValue) -> Bool {
        switch value {
        case .null, .string, .integer, .number:
            return true
        case .bool, .array, .object:
            return false
        }
    }

    private func jsonResponse(_ value: MCPJSONValue, status: Int) -> MCPHTTPResponse {
        MCPHTTPResponse.json(value, status: status)
    }

    private func errorResponse(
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

nonisolated private struct JSONRPCError: Error {
    let code: MCPJSONRPCErrorCode
    let message: String
}
