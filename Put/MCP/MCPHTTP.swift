import Foundation

nonisolated struct MCPHTTPRequest: Equatable, Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let body: Data

    init(
        method: String,
        path: String,
        headers: [String: String] = [:],
        body: Data = Data()
    ) {
        self.method = method.uppercased()
        self.path = path.split(separator: "?", maxSplits: 1).first.map(String.init) ?? path
        self.headers = Dictionary(
            headers.map { ($0.key.lowercased(), $0.value) },
            uniquingKeysWith: { _, new in new }
        )
        self.body = body
    }

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

nonisolated struct MCPHTTPResponse: Equatable, Sendable {
    let statusCode: Int
    let headers: [String: String]
    let body: Data

    init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    static func json(_ value: MCPJSONValue, status: Int = 200) -> MCPHTTPResponse {
        let data = (try? MCPJSONCoding.encode(value)) ?? Data()
        return MCPHTTPResponse(
            statusCode: status,
            headers: ["Content-Type": "application/json"],
            body: data
        )
    }

    static func text(
        _ text: String,
        status: Int,
        headers: [String: String] = [:]
    ) -> MCPHTTPResponse {
        var allHeaders = headers
        if allHeaders.keys.contains(where: { $0.lowercased() == "content-type" }) == false {
            allHeaders["Content-Type"] = "text/plain; charset=utf-8"
        }
        return MCPHTTPResponse(
            statusCode: status,
            headers: allHeaders,
            body: Data(text.utf8)
        )
    }
}

/// Constant-time bearer authentication and HTTP routing for the loopback MCP endpoint.
nonisolated enum MCPAuthorization {
    static func isAuthorized(request: MCPHTTPRequest, token: String) -> Bool {
        guard !token.isEmpty, let header = request.header("Authorization") else { return false }
        let parts = header.split(whereSeparator: \.isWhitespace)
        guard parts.count == 2, parts[0].lowercased() == "bearer" else { return false }
        return constantTimeEquals(String(parts[1]), token)
    }

    static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.utf8)
        let right = Array(rhs.utf8)
        var difference = left.count ^ right.count
        let count = max(left.count, right.count)
        for index in 0..<count {
            let leftByte: UInt8 = index < left.count ? left[index] : 0
            let rightByte: UInt8 = index < right.count ? right[index] : 0
            difference |= Int(leftByte ^ rightByte)
        }
        return difference == 0
    }
}

@MainActor
enum MCPHTTPRequestProcessor {
    static func respond(
        to request: MCPHTTPRequest,
        token: String,
        handler: MCPJSONRPCHandler
    ) async -> MCPHTTPResponse {
        guard MCPAuthorization.isAuthorized(request: request, token: token) else {
            return MCPHTTPResponse.text(
                "Unauthorized",
                status: 401,
                headers: ["WWW-Authenticate": "Bearer"]
            )
        }
        guard request.path == "/mcp" else {
            return MCPHTTPResponse.text("Not Found", status: 404)
        }
        guard request.method == "POST" else {
            return MCPHTTPResponse.text(
                "Method Not Allowed",
                status: 405,
                headers: ["Allow": "POST"]
            )
        }
        return await handler.handle(body: request.body)
    }
}
