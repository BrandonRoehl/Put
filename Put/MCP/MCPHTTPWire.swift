import Foundation

nonisolated struct MCPHTTPRequestHead: Equatable, Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    let contentLength: Int
}

nonisolated enum MCPHTTPWire {
    static let headerDelimiter = Data("\r\n\r\n".utf8)
    static let maxHeaderBytes = 64 * 1024
    static let maxBodyBytes = 1_048_576

    static func parseRequestHead(_ data: Data) -> MCPHTTPRequestHead? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", maxSplits: 2).map(String.init)
        guard parts.count >= 2 else { return nil }
        let method = parts[0].uppercased()
        let path = parts[1]
        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        let contentLength: Int
        if let raw = headers["content-length"] {
            guard let parsed = Int(raw), parsed >= 0, parsed <= maxBodyBytes else {
                return nil
            }
            contentLength = parsed
        } else {
            contentLength = 0
        }
        return MCPHTTPRequestHead(
            method: method,
            path: path,
            headers: headers,
            contentLength: contentLength
        )
    }

    static func serializeResponse(_ response: MCPHTTPResponse) -> Data {
        var headers = response.headers
        headers["Content-Length"] = String(response.body.count)
        headers["Connection"] = "close"
        var head = "HTTP/1.1 \(response.statusCode) \(reason(for: response.statusCode))\r\n"
        for name in headers.keys.sorted() {
            head += "\(name): \(headers[name] ?? "")\r\n"
        }
        head += "\r\n"
        return Data(head.utf8) + response.body
    }

    static func reason(for statusCode: Int) -> String {
        switch statusCode {
        case 200: "OK"
        case 202: "Accepted"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 404: "Not Found"
        case 405: "Method Not Allowed"
        case 413: "Payload Too Large"
        case 503: "Service Unavailable"
        default: "Response"
        }
    }
}
