import Foundation
import Testing

@testable import Put

struct MCPJSONRPCHandlerTests {
    private func makeHandler(
        store: SwiftDataPutStore? = nil,
        access: (any PutboardAccessProviding)? = nil
    ) throws -> (MCPJSONRPCHandler, SwiftDataPutStore) {
        let store = try store ?? MCPTestSupport.makeStore()
        let service = PutMCPToolService(
            store: store,
            access: access ?? UnrestrictedPutboardAccess()
        )
        return (MCPJSONRPCHandler(toolService: service, appVersion: "9.9"), store)
    }

    private func send(
        _ handler: MCPJSONRPCHandler,
        _ body: MCPJSONValue
    ) throws -> MCPHTTPResponse {
        handler.handle(body: try MCPTestSupport.data(body))
    }

    @Test func initializeNegotiatesProtocolAndReturnsServerCapabilities() throws {
        let (handler, _) = try makeHandler()
        for version in ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"] {
            let response = try send(
                handler,
                MCPTestSupport.requestBody(
                    id: .string("init"),
                    method: "initialize",
                    params: .object(["protocolVersion": .string(version)])
                )
            )
            #expect(response.statusCode == 200)
            #expect(response.headers["Content-Type"] == "application/json")
            let root = try MCPTestSupport.responseObject(response)
            #expect(root["jsonrpc"]?.stringValue == "2.0")
            #expect(root["id"]?.stringValue == "init")
            let result = try #require(root["result"]?.objectValue)
            #expect(result["protocolVersion"]?.stringValue == version)
            let capabilities = try #require(result["capabilities"]?.objectValue)
            #expect(capabilities["tools"]?.objectValue != nil)
            let serverInfo = try #require(result["serverInfo"]?.objectValue)
            #expect(serverInfo["name"]?.stringValue == "put")
            #expect(serverInfo["version"]?.stringValue == "9.9")
        }

        let unknownVersion = try send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "initialize",
                params: .object(["protocolVersion": .string("2099-01-01")])
            )
        )
        let unknownResult = try #require(
            try MCPTestSupport.responseObject(unknownVersion)["result"]?.objectValue
        )
        #expect(unknownResult["protocolVersion"]?.stringValue == MCPProtocolVersion.latest)

        let noVersion = try send(
            handler,
            MCPTestSupport.requestBody(id: .integer(3), method: "initialize")
        )
        let noVersionResult = try #require(
            try MCPTestSupport.responseObject(noVersion)["result"]?.objectValue
        )
        #expect(noVersionResult["protocolVersion"]?.stringValue == MCPProtocolVersion.latest)

        let notification = try send(
            handler,
            MCPTestSupport.requestBody(id: nil, method: "notifications/initialized")
        )
        #expect(notification.statusCode == 202)
        #expect(notification.body.isEmpty)

        let ping = try send(
            handler,
            MCPTestSupport.requestBody(id: .integer(4), method: "ping")
        )
        #expect(ping.statusCode == 200)
        let pingResult = try #require(
            try MCPTestSupport.responseObject(ping)["result"]?.objectValue
        )
        #expect(pingResult.isEmpty)
    }

    @Test func malformedAndInvalidMessagesReturnStandardJSONRPCErrors() throws {
        let (handler, _) = try makeHandler()

        let malformed = handler.handle(body: Data("{not json".utf8))
        #expect(malformed.statusCode == 400)
        let malformedRoot = try MCPTestSupport.responseObject(malformed)
        #expect(malformedRoot["id"] == .null)
        let malformedError = try #require(malformedRoot["error"]?.objectValue)
        #expect(malformedError["code"]?.intValue == -32700)

        let emptyBatch = try send(handler, .array([]))
        #expect(emptyBatch.statusCode == 400)
        let emptyBatchError = try #require(
            try MCPTestSupport.responseObject(emptyBatch)["error"]?.objectValue
        )
        #expect(emptyBatchError["code"]?.intValue == -32600)

        let invalidRequest = try send(handler, .object(["jsonrpc": .string("1.0")]))
        #expect(invalidRequest.statusCode == 200)
        let invalidError = try #require(
            try MCPTestSupport.responseObject(invalidRequest)["error"]?.objectValue
        )
        #expect(invalidError["code"]?.intValue == -32600)

        let unknownMethod = try send(
            handler,
            MCPTestSupport.requestBody(id: .integer(7), method: "no/such")
        )
        #expect(unknownMethod.statusCode == 200)
        let unknownRoot = try MCPTestSupport.responseObject(unknownMethod)
        #expect(unknownRoot["id"]?.intValue == 7)
        let unknownError = try #require(unknownRoot["error"]?.objectValue)
        #expect(unknownError["code"]?.intValue == -32601)

        let invalidParamsCases: [MCPJSONValue] = [
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "initialize",
                params: .array([])
            ),
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "initialize",
                params: .object(["protocolVersion": .integer(1)])
            ),
            MCPTestSupport.requestBody(id: .integer(3), method: "tools/call"),
            MCPTestSupport.requestBody(
                id: .integer(4),
                method: "tools/call",
                params: .object(["arguments": .object([:])])
            ),
            MCPTestSupport.requestBody(
                id: .integer(5),
                method: "tools/call",
                params: .object([
                    "name": .string("nope"),
                    "arguments": .object([:]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(6),
                method: "tools/call",
                params: .object([
                    "name": .string("list_putboards"),
                    "arguments": .array([]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(7),
                method: "tools/call",
                params: .object([
                    "name": .string("search_registers"),
                    "arguments": .object(["limit": .integer(0)]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(8),
                method: "tools/call",
                params: .object([
                    "name": .string("search_registers"),
                    "arguments": .object(["limit": .integer(101)]),
                ])
            ),
        ]
        for body in invalidParamsCases {
            let response = try send(handler, body)
            #expect(response.statusCode == 200)
            let error = try #require(
                try MCPTestSupport.responseObject(response)["error"]?.objectValue
            )
            #expect(error["code"]?.intValue == -32602)
        }

        let unknownNotification = try send(
            handler,
            MCPTestSupport.requestBody(id: nil, method: "unknown/notification")
        )
        #expect(unknownNotification.statusCode == 202)
        #expect(unknownNotification.body.isEmpty)

        let batch = try send(
            handler,
            .array([
                MCPTestSupport.requestBody(id: .integer(9), method: "ping"),
                MCPTestSupport.requestBody(id: nil, method: "notifications/initialized"),
            ])
        )
        #expect(batch.statusCode == 200)
        let batchResponses = try #require(
            try MCPTestSupport.decode(batch).arrayValue
        )
        #expect(batchResponses.count == 1)
        #expect(batchResponses[0].objectValue?["id"]?.intValue == 9)
    }

    @Test func toolsListReturnsExpectedSchemas() throws {
        let (handler, _) = try makeHandler()
        let response = try send(
            handler,
            MCPTestSupport.requestBody(id: .integer(1), method: "tools/list")
        )
        let root = try MCPTestSupport.responseObject(response)
        let result = try #require(root["result"]?.objectValue)
        let tools = try #require(result["tools"]?.arrayValue)
        #expect(tools.count == 6)
        #expect(
            tools.compactMap { $0.objectValue?["name"]?.stringValue } == [
                "list_putboards", "search_registers", "list_recent_registers",
                "get_register", "create_putboard", "move_register",
            ])

        let list = try #require(tools[0].objectValue)
        #expect(list["description"]?.stringValue?.isEmpty == false)
        let listInput = try #require(list["inputSchema"]?.objectValue)
        #expect(listInput["type"]?.stringValue == "object")
        #expect(listInput["properties"]?.objectValue?.isEmpty == true)
        #expect(listInput["additionalProperties"]?.boolValue == false)
        #expect(list["outputSchema"]?.objectValue != nil)

        let search = try #require(tools[1].objectValue)
        let searchInput = try #require(search["inputSchema"]?.objectValue)
        #expect(searchInput["type"]?.stringValue == "object")
        #expect(searchInput["additionalProperties"]?.boolValue == false)
        let properties = try #require(searchInput["properties"]?.objectValue)
        #expect(properties["query"]?.objectValue?["type"]?.stringValue == "string")
        #expect(properties["putboard_id"]?.objectValue?["format"]?.stringValue == "uuid")
        let kind = try #require(properties["kind"]?.objectValue)
        #expect(
            kind["enum"]?.arrayValue?.compactMap(\.stringValue) == [
                "text", "richText", "link", "image", "files",
            ])
        let limit = try #require(properties["limit"]?.objectValue)
        #expect(limit["type"]?.stringValue == "integer")
        #expect(limit["minimum"]?.intValue == 1)
        #expect(limit["maximum"]?.intValue == 100)
        #expect(limit["default"]?.intValue == 20)
        #expect(search["outputSchema"]?.objectValue != nil)

        let recent = try #require(tools[2].objectValue)
        let recentInput = try #require(recent["inputSchema"]?.objectValue)
        let recentProperties = try #require(recentInput["properties"]?.objectValue)
        #expect(recentProperties["putboard_id"] != nil)
        #expect(recentProperties["kind"] != nil)
        #expect(recentProperties["limit"] != nil)
        #expect(recent["outputSchema"]?.objectValue != nil)

        let get = try #require(tools[3].objectValue)
        let getInput = try #require(get["inputSchema"]?.objectValue)
        #expect(getInput["required"]?.arrayValue?.compactMap(\.stringValue) == ["id"])
        #expect(get["outputSchema"]?.objectValue != nil)

        let create = try #require(tools[4].objectValue)
        let createInput = try #require(create["inputSchema"]?.objectValue)
        #expect(createInput["required"]?.arrayValue?.compactMap(\.stringValue) == ["name"])
        #expect(create["outputSchema"]?.objectValue != nil)

        let move = try #require(tools[5].objectValue)
        let moveInput = try #require(move["inputSchema"]?.objectValue)
        #expect(
            moveInput["required"]?.arrayValue?.compactMap(\.stringValue) == [
                "register_id", "putboard_id",
            ])
        #expect(move["outputSchema"]?.objectValue != nil)
    }

    @Test func toolsCallReturnsStructuredContentAndToolErrors() throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
        _ = try MCPTestSupport.saveRegister(
            boardID: PutboardIdentifiers.clipboardHistory,
            text: "Findable text",
            in: store
        )
        _ = try MCPTestSupport.saveRegister(boardID: locked.id, text: "Hidden", in: store)
        let access = FakePutboardAccess()
        access.lockedBoardIDs = [locked.id]
        let (handler, _) = try makeHandler(store: store, access: access)

        let success = try send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "tools/call",
                params: .object([
                    "name": .string("search_registers"),
                    "arguments": .object(["query": .string("findable")]),
                ])
            )
        )
        let result = try #require(
            try MCPTestSupport.responseObject(success)["result"]?.objectValue
        )
        #expect(result["isError"]?.boolValue == false)
        let content = try #require(result["content"]?.arrayValue)
        #expect(content.count == 1)
        #expect(content[0].objectValue?["type"]?.stringValue == "text")
        let textPayload = try #require(content[0].objectValue?["text"]?.stringValue)
        let decodedText = try MCPJSONCoding.decode(MCPJSONValue.self, from: Data(textPayload.utf8))
        #expect(decodedText == result["structuredContent"])
        let registers = try #require(
            result["structuredContent"]?.objectValue?["registers"]?.arrayValue
        )
        #expect(registers.count == 1)

        let toolError = try send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "tools/call",
                params: .object([
                    "name": .string("search_registers"),
                    "arguments": .object(["putboard_id": .string(locked.id.uuidString)]),
                ])
            )
        )
        let errorResult = try #require(
            try MCPTestSupport.responseObject(toolError)["result"]?.objectValue
        )
        #expect(errorResult["isError"]?.boolValue == true)
        #expect(errorResult["structuredContent"] == nil)
        let errorContent = try #require(errorResult["content"]?.arrayValue)
        #expect(errorContent[0].objectValue?["text"]?.stringValue == "Putboard not found")
    }
}
