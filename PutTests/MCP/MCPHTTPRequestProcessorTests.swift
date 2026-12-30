import Foundation
import Testing

@testable import Put

struct MCPHTTPRequestProcessorTests {
    private let token = "test-token"

    @MainActor
    private func makeHandler(
        service: any MCPToolServicing
    ) -> MCPJSONRPCHandler {
        MCPJSONRPCHandler(toolService: service, appVersion: "1.0")
    }

    @Test func authorizationRejectsMissingAndWrongTokensWithoutInvokingTools() async throws {
        let spy = SpyMCPToolService()
        let handler = makeHandler(service: spy)
        let body = try MCPTestSupport.objectData(
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "tools/call",
                params: .object(["name": .string("list_register_bins")])
            ).objectValue ?? [:]
        )

        let missing = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(method: "POST", path: "/mcp", body: body),
            token: token,
            handler: handler
        )
        #expect(missing.statusCode == 401)
        #expect(spy.callCount == 0)

        let wrong = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/mcp",
                headers: ["Authorization": "Bearer wrong-token"],
                body: body
            ),
            token: token,
            handler: handler
        )
        #expect(wrong.statusCode == 401)
        #expect(spy.callCount == 0)

        let malformedHeader = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/mcp",
                headers: ["Authorization": "Basic \(token)"],
                body: body
            ),
            token: token,
            handler: handler
        )
        #expect(malformedHeader.statusCode == 401)
        #expect(spy.callCount == 0)

        let emptyToken = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/mcp",
                headers: ["Authorization": "Bearer "],
                body: body
            ),
            token: token,
            handler: handler
        )
        #expect(emptyToken.statusCode == 401)

        let accepted = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/mcp",
                headers: ["authorization": "bearer \(token)"],
                body: body
            ),
            token: token,
            handler: handler
        )
        #expect(accepted.statusCode == 200)
        #expect(spy.callCount == 1)
        #expect(accepted.headers["Content-Type"] == "application/json")
        #expect(MCPAuthorization.constantTimeEquals("a", "a"))
        #expect(!MCPAuthorization.constantTimeEquals("a", "b"))
        #expect(!MCPAuthorization.constantTimeEquals("a", "ab"))
    }

    @Test func routingRequiresAuthFirstAndRejectsUnsupportedMethodsAndPaths() async throws {
        let spy = SpyMCPToolService()
        let handler = makeHandler(service: spy)

        let unauthenticatedGet = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(method: "GET", path: "/mcp"),
            token: token,
            handler: handler
        )
        #expect(unauthenticatedGet.statusCode == 401)

        let get = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "GET",
                path: "/mcp",
                headers: ["Authorization": "Bearer \(token)"]
            ),
            token: token,
            handler: handler
        )
        #expect(get.statusCode == 405)
        #expect(get.headers["Allow"] == "POST")

        let unknownPath = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/health",
                headers: ["Authorization": "Bearer \(token)"]
            ),
            token: token,
            handler: handler
        )
        #expect(unknownPath.statusCode == 404)

        let unknownPathNoAuth = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(method: "GET", path: "/"),
            token: token,
            handler: handler
        )
        #expect(unknownPathNoAuth.statusCode == 401)

        let malformed = await MCPHTTPRequestProcessor.respond(
            to: MCPHTTPRequest(
                method: "POST",
                path: "/mcp",
                headers: ["Authorization": "Bearer \(token)"],
                body: Data("{bad".utf8)
            ),
            token: token,
            handler: handler
        )
        #expect(malformed.statusCode == 400)
        let malformedRoot = try MCPTestSupport.responseObject(malformed)
        #expect(malformedRoot["error"]?.objectValue?["code"]?.intValue == -32700)
        #expect(spy.callCount == 0)
    }

    @Test func wireParsingAndSerializationAreSafeAndDeterministic() throws {
        let raw = Data(
            ("POST /mcp?x=1 HTTP/1.1\r\n"
                + "Host: 127.0.0.1\r\n"
                + "Authorization: Bearer abc\r\n"
                + "Content-Length: 2\r\n\r\n{}").utf8
        )
        let range = try #require(raw.range(of: MCPHTTPWire.headerDelimiter))
        let headData = raw.subdata(in: 0..<range.lowerBound)
        let head = try #require(MCPHTTPWire.parseRequestHead(headData))
        #expect(head.method == "POST")
        #expect(head.path == "/mcp?x=1")
        #expect(head.headers["authorization"] == "Bearer abc")
        #expect(head.contentLength == 2)

        let invalidLength = MCPHTTPWire.parseRequestHead(
            Data("POST /mcp HTTP/1.1\r\nContent-Length: nope\r\n".utf8)
        )
        #expect(invalidLength == nil)
        let oversized = MCPHTTPWire.parseRequestHead(
            Data("POST /mcp HTTP/1.1\r\nContent-Length: \(MCPHTTPWire.maxBodyBytes + 1)\r\n".utf8)
        )
        #expect(oversized == nil)
        let invalidHead = MCPHTTPWire.parseRequestHead(Data("garbage".utf8))
        #expect(invalidHead == nil)

        let response = MCPHTTPResponse.json(.object(["ok": .bool(true)]), status: 200)
        let serialized = MCPHTTPWire.serializeResponse(response)
        let text = try #require(String(data: serialized, encoding: .utf8))
        #expect(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(text.contains("Connection: close\r\n"))
        #expect(text.contains("Content-Type: application/json\r\n"))
        #expect(text.hasSuffix("\r\n\r\n{\"ok\":true}"))

        let empty = MCPHTTPResponse(statusCode: 202)
        let emptyText = try #require(
            String(data: MCPHTTPWire.serializeResponse(empty), encoding: .utf8)
        )
        #expect(emptyText.contains("Content-Length: 0\r\n"))
    }
}
