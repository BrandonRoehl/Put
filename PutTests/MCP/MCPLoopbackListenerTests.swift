import Foundation
import Testing

@testable import Put

@MainActor
struct MCPLoopbackListenerTests {
    @Test func loopbackListenerServesAuthenticatedRequestsAndRejectsBadAuth() async throws {
        let store = try MCPTestSupport.makeStore()
        _ = try MCPTestSupport.saveRegister(
            boardID: RegisterBinIdentifiers.clipboardHistory,
            text: "Loopback text",
            in: store
        )
        let handler = MCPJSONRPCHandler(
            toolService: PutMCPToolService(store: store, access: UnrestrictedRegisterBinAccess()),
            appVersion: "1.0"
        )
        let listener = MCPLoopbackListener()
        let port = try await listener.start(port: 0) { request in
            await MCPHTTPRequestProcessor.respond(
                to: request,
                token: "loopback-token",
                handler: handler
            )
        }
        defer { listener.stop() }
        #expect(port != 0)
        let url = try #require(URL(string: "http://127.0.0.1:\(port)/mcp"))

        let body = try MCPTestSupport.data(
            MCPTestSupport.requestBody(id: .integer(1), method: "tools/list")
        )
        let authorized = try await send(
            url: url,
            method: "POST",
            token: "loopback-token",
            body: body
        )
        #expect(authorized.statusCode == 200)
        let root = try #require(
            try MCPJSONCoding.decode(MCPJSONValue.self, from: authorized.data).objectValue
        )
        let tools = try #require(
            root["result"]?.objectValue?["tools"]?.arrayValue
        )
        #expect(tools.count == 6)

        let unauthorized = try await send(
            url: url,
            method: "POST",
            token: "wrong",
            body: body
        )
        #expect(unauthorized.statusCode == 401)

        let getWithoutAuth = try await send(
            url: url,
            method: "GET",
            token: nil,
            body: Data()
        )
        #expect(getWithoutAuth.statusCode == 401)

        let getWithAuth = try await send(
            url: url,
            method: "GET",
            token: "loopback-token",
            body: Data()
        )
        #expect(getWithAuth.statusCode == 405)
    }

    @Test func bindConflictMapsToPortUnavailable() async throws {
        let first = MCPLoopbackListener()
        let port = try await first.start(port: 0) { _ in
            MCPHTTPResponse(statusCode: 200)
        }
        defer { first.stop() }
        let second = MCPLoopbackListener()
        do {
            _ = try await second.start(port: port) { _ in
                MCPHTTPResponse(statusCode: 200)
            }
            Issue.record("Expected bind conflict")
        } catch let error as MCPListenerError {
            #expect(error == .portUnavailable)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        second.stop()
    }

    private func send(
        url: URL,
        method: String,
        token: String?,
        body: Data
    ) async throws -> (statusCode: Int, data: Data) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 5
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if method == "POST" {
            request.httpBody = body
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try #require(response as? HTTPURLResponse)
        return (http.statusCode, data)
    }
}
