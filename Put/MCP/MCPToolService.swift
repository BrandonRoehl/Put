import Foundation

nonisolated enum MCPToolServiceError: Error, Equatable, Sendable {
    case invalidParams(String)
    case toolError(String)
}

nonisolated struct MCPToolDefinition: Equatable, Sendable {
    let name: String
    let description: String
    let inputSchema: MCPJSONValue
    let outputSchema: MCPJSONValue?

    var jsonValue: MCPJSONValue {
        var object: [String: MCPJSONValue] = [
            "name": .string(name),
            "description": .string(description),
            "inputSchema": inputSchema,
        ]
        if let outputSchema {
            object["outputSchema"] = outputSchema
        }
        return .object(object)
    }
}

@MainActor
protocol MCPToolServicing: AnyObject {
    var toolDefinitions: [MCPToolDefinition] { get }
    func callTool(name: String, arguments: [String: MCPJSONValue]) throws -> MCPJSONValue
}

/// Canonical-store-backed MCP tools. No image or file bytes cross this seam.
@MainActor
final class PutMCPToolService: MCPToolServicing {
    private let store: any PutStore
    private let access: any PutboardAccessProviding
    private let onStoreMutated: () -> Void

    init(
        store: any PutStore,
        access: any PutboardAccessProviding,
        onStoreMutated: @escaping () -> Void = {}
    ) {
        self.store = store
        self.access = access
        self.onStoreMutated = onStoreMutated
    }

    var toolDefinitions: [MCPToolDefinition] {
        [Self.listPutboardsDefinition, Self.searchRegistersDefinition]
    }

    func callTool(name: String, arguments: [String: MCPJSONValue]) throws -> MCPJSONValue {
        do {
            switch name {
            case MCPToolNames.listPutboards:
                return try listPutboards(arguments: arguments)
            case MCPToolNames.searchRegisters:
                return try searchRegisters(arguments: arguments)
            default:
                throw MCPToolServiceError.invalidParams("Unknown tool: \(name)")
            }
        } catch let error as MCPToolServiceError {
            throw error
        } catch {
            throw MCPToolServiceError.toolError("Storage failure")
        }
    }

    private func listPutboards(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(arguments, allowed: [])
        let boards = try accessibleBoards()
        let summaries = try boardSummaryMap(for: boards)
        let values = boards.compactMap { summaries[$0.id] }
        return .object(["putboards": .array(values)])
    }

    private func searchRegisters(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(
            arguments,
            allowed: ["query", "putboard_id", "kind", "limit"]
        )
        let query = try stringArgument("query", in: arguments) ?? ""
        let requestedBoardID = try uuidArgument("putboard_id", in: arguments)
        let kind = try kindArgument(in: arguments)
        let limit = try limitArgument(in: arguments)

        let boards = try accessibleBoards()
        let searchBoards: [PutboardSnapshot]
        if let requestedBoardID {
            guard let board = boards.first(where: { $0.id == requestedBoardID }) else {
                throw MCPToolServiceError.toolError("Putboard not found")
            }
            searchBoards = [board]
        } else {
            searchBoards = boards
        }
        let boardIDs = Set(searchBoards.map(\.id))
        let registers = try store.registerSearchSnapshots(
            inPutboardIDs: boardIDs,
            matching: query,
            kind: kind,
            limit: limit
        )
        let boardSummaries = try boardSummaryMap(for: boards)
        var results: [MCPJSONValue] = []
        results.reserveCapacity(registers.count)
        for register in registers {
            guard let boardID = register.putboardID, let board = boardSummaries[boardID] else {
                continue
            }
            results.append(Self.registerSummary(register, putboard: board))
        }
        return .object(["registers": .array(results)])
    }

    private func accessibleBoards() throws -> [PutboardSnapshot] {
        let boards = try access.accessiblePutboards(in: store)
        return boards.sorted { StorageSnapshotSorting.boards($0, $1) }
    }

    private func boardSummaryMap(
        for boards: [PutboardSnapshot]
    ) throws -> [UUID: MCPJSONValue] {
        var summaries: [UUID: MCPJSONValue] = [:]
        for board in boards {
            let count = try store.registerCount(onPutboard: board.id)
            summaries[board.id] = Self.putboardSummary(board, registerCount: count)
        }
        return summaries
    }

    private func rejectUnexpectedArguments(
        _ arguments: [String: MCPJSONValue],
        allowed: Set<String>
    ) throws {
        if let unexpected = arguments.keys.filter({ !allowed.contains($0) }).sorted().first {
            throw MCPToolServiceError.invalidParams("Unexpected argument: \(unexpected)")
        }
    }

    private func stringArgument(
        _ name: String,
        in arguments: [String: MCPJSONValue]
    ) throws -> String? {
        guard let value = arguments[name] else { return nil }
        guard let string = value.stringValue else {
            throw MCPToolServiceError.invalidParams("\(name) must be a string")
        }
        return string
    }

    private func uuidArgument(
        _ name: String,
        in arguments: [String: MCPJSONValue]
    ) throws -> UUID? {
        guard let value = arguments[name] else { return nil }
        guard let string = value.stringValue, let uuid = UUID(uuidString: string) else {
            throw MCPToolServiceError.invalidParams("\(name) must be a valid UUID")
        }
        return uuid
    }

    private func kindArgument(
        in arguments: [String: MCPJSONValue]
    ) throws -> RegisterKind? {
        guard let value = arguments["kind"] else { return nil }
        guard let string = value.stringValue, let kind = RegisterKind(rawValue: string) else {
            throw MCPToolServiceError.invalidParams(
                "kind must be one of: text, richText, link, image, files"
            )
        }
        return kind
    }

    private func limitArgument(
        in arguments: [String: MCPJSONValue]
    ) throws -> Int {
        guard let value = arguments["limit"] else { return 20 }
        guard let limit = value.intValue else {
            throw MCPToolServiceError.invalidParams(
                "limit must be an integer between 1 and 100"
            )
        }
        guard (1...100).contains(limit) else {
            throw MCPToolServiceError.invalidParams(
                "limit must be between 1 and 100"
            )
        }
        return limit
    }

    static func putboardSummary(
        _ board: PutboardSnapshot,
        registerCount: Int
    ) -> MCPJSONValue {
        .object([
            "id": .string(board.id.uuidString),
            "name": .string(board.name),
            "color": .string(board.color.rawValue),
            "is_clipboard_history": .bool(board.isClipboardHistory),
            "register_count": .integer(registerCount),
        ])
    }

    static func registerSummary(
        _ register: RegisterSnapshot,
        putboard: MCPJSONValue
    ) -> MCPJSONValue {
        let fullText = plainText(for: register)
        let characterCount = fullText.count
        let preview = String(fullText.prefix(MCPPreviewRules.maxCharacters))
        return .object([
            "id": .string(register.id.uuidString),
            "kind": .string(register.kind.rawValue),
            "text_preview": .string(preview),
            "text_truncated": .bool(characterCount > MCPPreviewRules.maxCharacters),
            "character_count": .integer(characterCount),
            "source_app": .object([
                "bundle_id": .stringOrNull(register.sourceAppBundleID),
                "name": .stringOrNull(register.sourceAppName),
            ]),
            "putboard": putboard,
            "capture_time": iso8601(register.captureTime),
            "entry_time": iso8601(register.entryTime),
        ])
    }

    static func plainText(for register: RegisterSnapshot) -> String {
        if let text = register.text, !text.isEmpty { return text }
        if let snapshot = register.capturedSnapshot, let projection = snapshot.plainTextProjection {
            return projection
        }
        if let metadata = register.localMetadata, !metadata.files.isEmpty {
            return metadata.fileDisplayNames.joined(separator: "\n")
        }
        return register.text ?? ""
    }

    private static func iso8601(_ date: Date?) -> MCPJSONValue {
        guard let date else { return .null }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return .string(formatter.string(from: date))
    }

    private static let listPutboardsDefinition = MCPToolDefinition(
        name: MCPToolNames.listPutboards,
        description: "List accessible Putboards in Putboard order with Register counts.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([:]),
            "additionalProperties": .bool(false),
        ]),
        outputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "putboards": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "id": .object(["type": .string("string")]),
                            "name": .object(["type": .string("string")]),
                            "color": .object(["type": .string("string")]),
                            "is_clipboard_history": .object(["type": .string("boolean")]),
                            "register_count": .object(["type": .string("integer")]),
                        ]),
                        "required": .array([
                            .string("id"), .string("name"), .string("color"),
                            .string("is_clipboard_history"), .string("register_count"),
                        ]),
                    ]),
                ])
            ]),
            "required": .array([.string("putboards")]),
        ])
    )

    private static let searchRegistersDefinition = MCPToolDefinition(
        name: MCPToolNames.searchRegisters,
        description:
            "Search accessible Registers across Putboards using Put's searchable-text rules. "
            + "Returns summaries newest-entered first and never returns image or file bytes.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "query": .object([
                    "type": .string("string"),
                    "description": .string(
                        "Case- and diacritic-insensitive substring to match; empty matches all."
                    ),
                    "default": .string(""),
                ]),
                "putboard_id": .object([
                    "type": .string("string"),
                    "format": .string("uuid"),
                    "description": .string("Optional accessible Putboard UUID filter."),
                ]),
                "kind": .object([
                    "type": .string("string"),
                    "enum": .array(
                        RegisterKind.allCases.map { .string($0.rawValue) }
                    ),
                    "description": .string("Optional Register kind filter."),
                ]),
                "limit": .object([
                    "type": .string("integer"),
                    "minimum": .integer(1),
                    "maximum": .integer(100),
                    "default": .integer(20),
                    "description": .string("Maximum number of summaries to return."),
                ]),
            ]),
            "additionalProperties": .bool(false),
        ]),
        outputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "registers": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "id": .object(["type": .string("string")]),
                            "kind": .object([
                                "type": .string("string"),
                                "enum": .array(
                                    RegisterKind.allCases.map { .string($0.rawValue) }
                                ),
                            ]),
                            "text_preview": .object(["type": .string("string")]),
                            "text_truncated": .object(["type": .string("boolean")]),
                            "character_count": .object(["type": .string("integer")]),
                            "source_app": .object([
                                "type": .string("object"),
                                "properties": .object([
                                    "bundle_id": .object([
                                        "type": .array([.string("string"), .string("null")])
                                    ]),
                                    "name": .object([
                                        "type": .array([.string("string"), .string("null")])
                                    ]),
                                ]),
                            ]),
                            "putboard": .object(["type": .string("object")]),
                            "capture_time": .object([
                                "type": .array([.string("string"), .string("null")])
                            ]),
                            "entry_time": .object([
                                "type": .array([.string("string"), .string("null")])
                            ]),
                        ]),
                        "required": .array([
                            .string("id"), .string("kind"), .string("text_preview"),
                            .string("text_truncated"), .string("character_count"),
                            .string("source_app"), .string("putboard"),
                            .string("capture_time"), .string("entry_time"),
                        ]),
                    ]),
                ])
            ]),
            "required": .array([.string("registers")]),
        ])
    )

    /// Reserved for write tools added by later tickets; reads never mutate state.
    func noteStoreMutated() {
        onStoreMutated()
    }
}
