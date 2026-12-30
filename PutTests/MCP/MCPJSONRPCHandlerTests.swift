import Foundation
import Testing

@testable import Put

struct MCPJSONRPCHandlerTests {
    private func makeHandler(
        store: SwiftDataPutStore? = nil,
        access: (any RegisterBinAccessProviding)? = nil
    ) throws -> (MCPJSONRPCHandler, SwiftDataPutStore) {
        let store = try store ?? MCPTestSupport.makeStore()
        let service = PutMCPToolService(
            store: store,
            access: access ?? UnrestrictedRegisterBinAccess()
        )
        return (MCPJSONRPCHandler(toolService: service, appVersion: "9.9"), store)
    }

    private func send(
        _ handler: MCPJSONRPCHandler,
        _ body: MCPJSONValue
    ) async throws -> MCPHTTPResponse {
        await handler.handle(body: try MCPTestSupport.data(body))
    }

    @Test func initializeNegotiatesProtocolAndReturnsServerCapabilities() async throws {
        let (handler, _) = try makeHandler()
        for version in ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"] {
            let response = try await send(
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

        let unknownVersion = try await send(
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

        let noVersion = try await send(
            handler,
            MCPTestSupport.requestBody(id: .integer(3), method: "initialize")
        )
        let noVersionResult = try #require(
            try MCPTestSupport.responseObject(noVersion)["result"]?.objectValue
        )
        #expect(noVersionResult["protocolVersion"]?.stringValue == MCPProtocolVersion.latest)

        let notification = try await send(
            handler,
            MCPTestSupport.requestBody(id: nil, method: "notifications/initialized")
        )
        #expect(notification.statusCode == 202)
        #expect(notification.body.isEmpty)

        let ping = try await send(
            handler,
            MCPTestSupport.requestBody(id: .integer(4), method: "ping")
        )
        #expect(ping.statusCode == 200)
        let pingResult = try #require(
            try MCPTestSupport.responseObject(ping)["result"]?.objectValue
        )
        #expect(pingResult.isEmpty)
    }

    @Test func malformedAndInvalidMessagesReturnStandardJSONRPCErrors() async throws {
        let (handler, _) = try makeHandler()

        let malformed = await handler.handle(body: Data("{not json".utf8))
        #expect(malformed.statusCode == 400)
        let malformedRoot = try MCPTestSupport.responseObject(malformed)
        #expect(malformedRoot["id"] == .null)
        let malformedError = try #require(malformedRoot["error"]?.objectValue)
        #expect(malformedError["code"]?.intValue == -32700)

        let emptyBatch = try await send(handler, .array([]))
        #expect(emptyBatch.statusCode == 400)
        let emptyBatchError = try #require(
            try MCPTestSupport.responseObject(emptyBatch)["error"]?.objectValue
        )
        #expect(emptyBatchError["code"]?.intValue == -32600)

        let invalidRequest = try await send(handler, .object(["jsonrpc": .string("1.0")]))
        #expect(invalidRequest.statusCode == 200)
        let invalidError = try #require(
            try MCPTestSupport.responseObject(invalidRequest)["error"]?.objectValue
        )
        #expect(invalidError["code"]?.intValue == -32600)

        let unknownMethod = try await send(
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
                    "name": .string("list_register_bins"),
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
            MCPTestSupport.requestBody(
                id: .integer(9),
                method: "tools/call",
                params: .object([
                    "name": .string("get_register"),
                    "arguments": .object([:]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(10),
                method: "tools/call",
                params: .object([
                    "name": .string("get_register"),
                    "arguments": .object(["id": .string("not-a-uuid")]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(11),
                method: "tools/call",
                params: .object([
                    "name": .string("list_recent_registers"),
                    "arguments": .object(["limit": .integer(0)]),
                ])
            ),
            MCPTestSupport.requestBody(
                id: .integer(12),
                method: "tools/call",
                params: .object([
                    "name": .string("list_recent_registers"),
                    "arguments": .object(["limit": .integer(101)]),
                ])
            ),
        ]
        for body in invalidParamsCases {
            let response = try await send(handler, body)
            #expect(response.statusCode == 200)
            let error = try #require(
                try MCPTestSupport.responseObject(response)["error"]?.objectValue
            )
            #expect(error["code"]?.intValue == -32602)
        }

        let unknownNotification = try await send(
            handler,
            MCPTestSupport.requestBody(id: nil, method: "unknown/notification")
        )
        #expect(unknownNotification.statusCode == 202)
        #expect(unknownNotification.body.isEmpty)

        let batch = try await send(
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

    @Test func toolsListReturnsExpectedSchemas() async throws {
        let (handler, _) = try makeHandler()
        let response = try await send(
            handler,
            MCPTestSupport.requestBody(id: .integer(1), method: "tools/list")
        )
        let root = try MCPTestSupport.responseObject(response)
        let result = try #require(root["result"]?.objectValue)
        let tools = try #require(result["tools"]?.arrayValue)
        #expect(tools.count == 6)
        #expect(
            tools.compactMap { $0.objectValue?["name"]?.stringValue } == [
                "list_register_bins", "search_registers", "get_register",
                "list_recent_registers", "create_register_bin", "move_register",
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
        #expect(properties["register_bin_id"]?.objectValue?["format"]?.stringValue == "uuid")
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

        let get = try #require(tools[2].objectValue)
        #expect(get["description"]?.stringValue?.isEmpty == false)
        let getInput = try #require(get["inputSchema"]?.objectValue)
        #expect(getInput["type"]?.stringValue == "object")
        #expect(getInput["additionalProperties"]?.boolValue == false)
        #expect(getInput["required"]?.arrayValue?.compactMap(\.stringValue) == ["id"])
        let getProperties = try #require(getInput["properties"]?.objectValue)
        #expect(getProperties["id"]?.objectValue?["type"]?.stringValue == "string")
        #expect(getProperties["id"]?.objectValue?["format"]?.stringValue == "uuid")
        let getOutput = try #require(get["outputSchema"]?.objectValue)
        let getOutputProperties = try #require(getOutput["properties"]?.objectValue)
        for key in [
            "id", "kind", "text", "urls", "file_names", "source_app", "registerBin",
            "capture_time", "entry_time", "is_local_only", "has_image_data",
            "has_file_data",
        ] {
            #expect(getOutputProperties[key] != nil)
            #expect(
                getOutput["required"]?.arrayValue?.contains(.string(key)) == true
            )
        }
        #expect(getOutputProperties["urls"]?.objectValue?["type"]?.stringValue == "array")
        #expect(
            getOutputProperties["file_names"]?.objectValue?["type"]?.stringValue == "array"
        )
        #expect(
            getOutputProperties["is_local_only"]?.objectValue?["type"]?.stringValue
                == "boolean"
        )

        let recent = try #require(tools[3].objectValue)
        #expect(recent["description"]?.stringValue?.isEmpty == false)
        let recentInput = try #require(recent["inputSchema"]?.objectValue)
        #expect(recentInput["type"]?.stringValue == "object")
        #expect(recentInput["additionalProperties"]?.boolValue == false)
        let recentProperties = try #require(recentInput["properties"]?.objectValue)
        #expect(
            recentProperties["register_bin_id"]?.objectValue?["format"]?.stringValue == "uuid"
        )
        #expect(
            recentProperties["kind"]?.objectValue?["enum"]?.arrayValue?
                .compactMap(\.stringValue) == ["text", "richText", "link", "image", "files"]
        )
        let recentLimit = try #require(recentProperties["limit"]?.objectValue)
        #expect(recentLimit["type"]?.stringValue == "integer")
        #expect(recentLimit["minimum"]?.intValue == 1)
        #expect(recentLimit["maximum"]?.intValue == 100)
        #expect(recentLimit["default"]?.intValue == 20)
        #expect(recent["outputSchema"]?.objectValue != nil)

        let create = try #require(tools[4].objectValue)
        #expect(create["description"]?.stringValue?.isEmpty == false)
        let createInput = try #require(create["inputSchema"]?.objectValue)
        #expect(createInput["type"]?.stringValue == "object")
        #expect(createInput["additionalProperties"]?.boolValue == false)
        #expect(
            createInput["required"]?.arrayValue?.compactMap(\.stringValue) == ["name"])
        let createProperties = try #require(createInput["properties"]?.objectValue)
        #expect(createProperties["name"]?.objectValue?["type"]?.stringValue == "string")
        let color = try #require(createProperties["color"]?.objectValue)
        #expect(
            color["enum"]?.arrayValue?.compactMap(\.stringValue)
                == RegisterBinPalette.allCases.map(\.rawValue))
        #expect(color["default"]?.stringValue == "gray")
        let createOutput = try #require(create["outputSchema"]?.objectValue)
        let createOutputProperties = try #require(createOutput["properties"]?.objectValue)
        #expect(createOutputProperties["name"]?.objectValue != nil)
        #expect(createOutputProperties["register_count"]?.objectValue != nil)

        let move = try #require(tools[5].objectValue)
        #expect(move["description"]?.stringValue?.isEmpty == false)
        let moveInput = try #require(move["inputSchema"]?.objectValue)
        #expect(moveInput["type"]?.stringValue == "object")
        #expect(moveInput["additionalProperties"]?.boolValue == false)
        #expect(
            moveInput["required"]?.arrayValue?.compactMap(\.stringValue) == [
                "register_id", "register_bin_id",
            ])
        let moveProperties = try #require(moveInput["properties"]?.objectValue)
        #expect(moveProperties["register_id"]?.objectValue?["format"]?.stringValue == "uuid")
        #expect(moveProperties["register_bin_id"]?.objectValue?["format"]?.stringValue == "uuid")
        let moveOutput = try #require(move["outputSchema"]?.objectValue)
        let moveOutputProperties = try #require(moveOutput["properties"]?.objectValue)
        #expect(moveOutputProperties["text_preview"]?.objectValue != nil)
        #expect(moveOutputProperties["registerBin"]?.objectValue != nil)
    }

    @Test func toolsCallReturnsStructuredContentAndToolErrors() async throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
        _ = try MCPTestSupport.saveRegister(
            boardID: RegisterBinIdentifiers.clipboardHistory,
            text: "Findable text",
            in: store
        )
        _ = try MCPTestSupport.saveRegister(boardID: locked.id, text: "Hidden", in: store)
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [locked.id]
        let (handler, _) = try makeHandler(store: store, access: access)

        let success = try await send(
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

        let toolError = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "tools/call",
                params: .object([
                    "name": .string("search_registers"),
                    "arguments": .object(["register_bin_id": .string(locked.id.uuidString)]),
                ])
            )
        )
        let errorResult = try #require(
            try MCPTestSupport.responseObject(toolError)["result"]?.objectValue
        )
        #expect(errorResult["isError"]?.boolValue == true)
        #expect(errorResult["structuredContent"] == nil)
        let errorContent = try #require(errorResult["content"]?.arrayValue)
        #expect(errorContent[0].objectValue?["text"]?.stringValue == "Bin not found")
    }

    @Test func handlerDispatchesGetAndRecentToolsWithEquivalentNotFoundErrors() async throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
        let accessibleID = UUID(uuidString: "40000000-0000-0000-0000-000000000001")!
        let lockedID = UUID(uuidString: "40000000-0000-0000-0000-000000000002")!
        let missingID = UUID(uuidString: "40000000-0000-0000-0000-000000000003")!
        _ = try MCPTestSupport.saveRegister(
            id: accessibleID,
            boardID: RegisterBinIdentifiers.clipboardHistory,
            text: "Visible detail",
            entryTime: MCPTestSupport.base.addingTimeInterval(10),
            in: store
        )
        _ = try MCPTestSupport.saveRegister(
            id: lockedID,
            boardID: locked.id,
            text: "Locked detail",
            entryTime: MCPTestSupport.base.addingTimeInterval(20),
            in: store
        )
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [locked.id]
        let (handler, _) = try makeHandler(store: store, access: access)

        let getResponse = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "tools/call",
                params: .object([
                    "name": .string("get_register"),
                    "arguments": .object(["id": .string(accessibleID.uuidString)]),
                ])
            )
        )
        let getResult = try #require(
            try MCPTestSupport.responseObject(getResponse)["result"]?.objectValue
        )
        #expect(getResult["isError"]?.boolValue == false)
        let detail = try #require(getResult["structuredContent"]?.objectValue)
        #expect(detail["id"]?.stringValue == accessibleID.uuidString)
        #expect(detail["text"]?.stringValue == "Visible detail")
        let getText = try #require(
            getResult["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue
        )
        let decodedGet = try MCPJSONCoding.decode(
            MCPJSONValue.self,
            from: Data(getText.utf8)
        )
        #expect(decodedGet == getResult["structuredContent"])

        let recentResponse = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "tools/call",
                params: .object([
                    "name": .string("list_recent_registers"),
                    "arguments": .object(["limit": .integer(1)]),
                ])
            )
        )
        let recentResult = try #require(
            try MCPTestSupport.responseObject(recentResponse)["result"]?.objectValue
        )
        #expect(recentResult["isError"]?.boolValue == false)
        let recentRegisters = try #require(
            recentResult["structuredContent"]?.objectValue?["registers"]?.arrayValue
        )
        #expect(recentRegisters.count == 1)
        #expect(
            recentRegisters[0].objectValue?["id"]?.stringValue == accessibleID.uuidString
        )

        func toolErrorResult(for id: UUID) async throws -> MCPJSONValue {
            let response = try await send(
                handler,
                MCPTestSupport.requestBody(
                    id: .integer(3),
                    method: "tools/call",
                    params: .object([
                        "name": .string("get_register"),
                        "arguments": .object(["id": .string(id.uuidString)]),
                    ])
                )
            )
            return try #require(
                try MCPTestSupport.responseObject(response)["result"]
            )
        }
        let lockedResult = try await toolErrorResult(for: lockedID)
        let missingResult = try await toolErrorResult(for: missingID)
        #expect(lockedResult == missingResult)
        let lockedObject = try #require(lockedResult.objectValue)
        #expect(lockedObject["isError"]?.boolValue == true)
        #expect(lockedObject["structuredContent"] == nil)
        #expect(
            lockedObject["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue
                == "Register not found"
        )
    }

    @Test func toolsCallDispatchesWriteToolsAndReturnsToolErrors() async throws {
        let store = try MCPTestSupport.makeStore()
        let locked = try MCPTestSupport.saveBoard(name: "Locked", order: 1, in: store)
        let access = FakeRegisterBinAccess()
        access.lockedBoardIDs = [locked.id]
        let registerID = UUID()
        _ = try MCPTestSupport.saveRegister(
            id: registerID,
            boardID: RegisterBinIdentifiers.clipboardHistory,
            text: "Move via handler",
            captureTime: MCPTestSupport.base.addingTimeInterval(2),
            entryTime: MCPTestSupport.base.addingTimeInterval(10),
            in: store
        )
        let moveDate = MCPTestSupport.base.addingTimeInterval(100)
        var refreshCount = 0
        let service = PutMCPToolService(
            store: store,
            access: access,
            now: { moveDate },
            onStoreMutated: { refreshCount += 1 }
        )
        let handler = MCPJSONRPCHandler(toolService: service, appVersion: "1.0")

        let blank = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(1),
                method: "tools/call",
                params: .object([
                    "name": .string("create_register_bin"),
                    "arguments": .object(["name": .string("   ")]),
                ])
            )
        )
        let blankResult = try #require(
            try MCPTestSupport.responseObject(blank)["result"]?.objectValue
        )
        #expect(blankResult["isError"]?.boolValue == true)
        #expect(
            blankResult["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue
                == "Name cannot be blank")
        #expect(refreshCount == 0)

        let created = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(2),
                method: "tools/call",
                params: .object([
                    "name": .string("create_register_bin"),
                    "arguments": .object([
                        "name": .string("  Handler Board  "),
                        "color": .string("pink"),
                    ]),
                ])
            )
        )
        let createdResult = try #require(
            try MCPTestSupport.responseObject(created)["result"]?.objectValue
        )
        #expect(createdResult["isError"]?.boolValue == false)
        let createdSummary = try #require(
            createdResult["structuredContent"]?.objectValue
        )
        #expect(createdSummary["name"]?.stringValue == "Handler Board")
        #expect(createdSummary["color"]?.stringValue == "pink")
        #expect(createdSummary["register_count"]?.intValue == 0)
        let boardIDString = try #require(createdSummary["id"]?.stringValue)
        let boardID = try #require(UUID(uuidString: boardIDString))
        #expect(refreshCount == 1)

        let lockedTarget = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(3),
                method: "tools/call",
                params: .object([
                    "name": .string("move_register"),
                    "arguments": .object([
                        "register_id": .string(registerID.uuidString),
                        "register_bin_id": .string(locked.id.uuidString),
                    ]),
                ])
            )
        )
        let lockedResult = try #require(
            try MCPTestSupport.responseObject(lockedTarget)["result"]?.objectValue
        )
        #expect(lockedResult["isError"]?.boolValue == true)
        #expect(
            lockedResult["content"]?.arrayValue?.first?.objectValue?["text"]?.stringValue
                == "Bin not found")
        #expect(lockedResult["structuredContent"] == nil)
        #expect(refreshCount == 1)
        #expect(try store.register(id: registerID)?.registerBinID == RegisterBinIdentifiers.clipboardHistory)

        let moved = try await send(
            handler,
            MCPTestSupport.requestBody(
                id: .integer(4),
                method: "tools/call",
                params: .object([
                    "name": .string("move_register"),
                    "arguments": .object([
                        "register_id": .string(registerID.uuidString),
                        "register_bin_id": .string(boardID.uuidString),
                    ]),
                ])
            )
        )
        let movedResult = try #require(
            try MCPTestSupport.responseObject(moved)["result"]?.objectValue
        )
        #expect(movedResult["isError"]?.boolValue == false)
        let movedSummary = try #require(
            movedResult["structuredContent"]?.objectValue
        )
        #expect(movedSummary["id"]?.stringValue == registerID.uuidString)
        #expect(movedSummary["registerBin"]?.objectValue?["id"]?.stringValue == boardID.uuidString)
        #expect(movedSummary["registerBin"]?.objectValue?["register_count"]?.intValue == 1)
        #expect(refreshCount == 2)
        #expect(try store.register(id: registerID)?.registerBinID == boardID)
    }
}
