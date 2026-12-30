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
    private let now: () -> Date
    private let onStoreMutated: () -> Void

    init(
        store: any PutStore,
        access: any PutboardAccessProviding,
        now: @escaping () -> Date = Date.init,
        onStoreMutated: @escaping () -> Void = {}
    ) {
        self.store = store
        self.access = access
        self.now = now
        self.onStoreMutated = onStoreMutated
    }

    var toolDefinitions: [MCPToolDefinition] {
        [
            Self.listPutboardsDefinition,
            Self.searchRegistersDefinition,
            Self.getRegisterDefinition,
            Self.listRecentRegistersDefinition,
            Self.createPutboardDefinition,
            Self.moveRegisterDefinition,
        ]
    }

    func callTool(name: String, arguments: [String: MCPJSONValue]) throws -> MCPJSONValue {
        do {
            switch name {
            case MCPToolNames.listPutboards:
                return try listPutboards(arguments: arguments)
            case MCPToolNames.searchRegisters:
                return try searchRegisters(arguments: arguments)
            case MCPToolNames.getRegister:
                return try getRegister(arguments: arguments)
            case MCPToolNames.listRecentRegisters:
                return try listRecentRegisters(arguments: arguments)
            case MCPToolNames.createPutboard:
                return try createPutboard(arguments: arguments)
            case MCPToolNames.moveRegister:
                return try moveRegister(arguments: arguments)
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

    private func getRegister(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(arguments, allowed: ["id"])
        guard let id = try uuidArgument("id", in: arguments) else {
            throw MCPToolServiceError.invalidParams("id is required")
        }
        let boards = try accessibleBoards()
        guard let register = try store.register(id: id),
            let boardID = register.putboardID,
            let board = boards.first(where: { $0.id == boardID })
        else {
            throw MCPToolServiceError.toolError("Register not found")
        }
        let count = try store.registerCount(onPutboard: board.id)
        let putboard = Self.putboardSummary(board, registerCount: count)
        return Self.registerDetail(register, putboard: putboard)
    }

    private func listRecentRegisters(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(
            arguments,
            allowed: ["putboard_id", "kind", "limit"]
        )
        let requestedBoardID = try uuidArgument("putboard_id", in: arguments)
        let kind = try kindArgument(in: arguments)
        let limit = try limitArgument(in: arguments)

        let boards = try accessibleBoards()
        let targetBoards: [PutboardSnapshot]
        if let requestedBoardID {
            guard let board = boards.first(where: { $0.id == requestedBoardID }) else {
                throw MCPToolServiceError.toolError("Putboard not found")
            }
            targetBoards = [board]
        } else {
            targetBoards = boards
        }
        let boardIDs = Set(targetBoards.map(\.id))
        let registers = try store.registerSearchSnapshots(
            inPutboardIDs: boardIDs,
            matching: "",
            kind: kind,
            limit: limit
        )
        let boardSummaries = try boardSummaryMap(for: targetBoards)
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

    private func createPutboard(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(arguments, allowed: ["name", "color"])
        guard let rawName = arguments["name"] else {
            throw MCPToolServiceError.invalidParams("name is required")
        }
        guard let name = rawName.stringValue else {
            throw MCPToolServiceError.invalidParams("name must be a string")
        }
        guard let normalized = PutboardRules.normalizedName(name) else {
            throw MCPToolServiceError.toolError("Name cannot be blank")
        }
        let color = try paletteArgument(in: arguments)
        let board = try store.createPutboard(
            name: normalized,
            color: color,
            at: now()
        )
        let summary = Self.putboardSummary(board, registerCount: 0)
        noteStoreMutated()
        return summary
    }

    private func moveRegister(
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        try rejectUnexpectedArguments(
            arguments,
            allowed: ["register_id", "putboard_id"]
        )
        let registerID = try requiredUUIDArgument("register_id", in: arguments)
        let destinationID = try requiredUUIDArgument("putboard_id", in: arguments)

        guard let register = try store.register(id: registerID),
            let sourceBoardID = register.putboardID,
            try access.isPutboardAccessible(sourceBoardID, in: store)
        else {
            throw MCPToolServiceError.toolError("Register not found")
        }
        guard let destination = try store.putboard(id: destinationID),
            try access.isPutboardAccessible(destinationID, in: store)
        else {
            throw MCPToolServiceError.toolError("Putboard not found")
        }

        // Compute the post-move destination count before mutating so no read
        // after a committed move can turn success into an error.
        let destinationCountBefore = try store.registerCount(onPutboard: destinationID)
        let destinationCountAfter: Int
        if sourceBoardID == destinationID {
            destinationCountAfter = destinationCountBefore
        } else if destinationID == PutboardIdentifiers.clipboardHistory {
            let capacity = max(0, try store.historyCapacity())
            destinationCountAfter = min(destinationCountBefore + 1, capacity)
        } else {
            destinationCountAfter = destinationCountBefore + 1
        }

        let moveDate = now()
        let moved: RegisterSnapshot
        do {
            guard
                let snapshot = try store.moveRegister(
                    id: registerID,
                    toPutboard: destinationID,
                    at: moveDate
                )
            else {
                throw MCPToolServiceError.toolError("Register not found")
            }
            moved = snapshot
        } catch let error as PutStoreError {
            throw mapStoreError(error)
        }
        let boardSummary = Self.putboardSummary(
            destination,
            registerCount: destinationCountAfter
        )
        let summary = Self.registerSummary(moved, putboard: boardSummary)
        noteStoreMutated()
        return summary
    }

    private func mapStoreError(_ error: PutStoreError) -> MCPToolServiceError {
        switch error {
        case .registerNotFound:
            return .toolError("Register not found")
        case .putboardNotFound:
            return .toolError("Putboard not found")
        case .invalidHistoryCapacity:
            return .toolError("Storage failure")
        }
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

    private func requiredUUIDArgument(
        _ name: String,
        in arguments: [String: MCPJSONValue]
    ) throws -> UUID {
        guard let value = arguments[name] else {
            throw MCPToolServiceError.invalidParams("\(name) is required")
        }
        guard let string = value.stringValue, let uuid = UUID(uuidString: string) else {
            throw MCPToolServiceError.invalidParams("\(name) must be a valid UUID")
        }
        return uuid
    }

    private func paletteArgument(
        in arguments: [String: MCPJSONValue]
    ) throws -> PutboardPalette {
        guard let value = arguments["color"] else { return PutboardRules.defaultColor }
        let allowed = PutboardPalette.allCases.map(\.rawValue).joined(separator: ", ")
        guard let string = value.stringValue, let color = PutboardPalette(rawValue: string) else {
            throw MCPToolServiceError.invalidParams(
                "color must be one of: \(allowed)"
            )
        }
        return color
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

    static func registerDetail(
        _ register: RegisterSnapshot,
        putboard: MCPJSONValue
    ) -> MCPJSONValue {
        let snapshot = register.capturedSnapshot
        let text = plainText(for: register, snapshot: snapshot)
        let urls = nonFileURLs(for: register, snapshot: snapshot)
        let fileNames = register.fileDisplayNames
        let hasFileData =
            register.kind == .files
            || !(register.localMetadata?.files.isEmpty ?? true)
            || snapshot?.items.contains(where: { item in
                item.hasFileData || !item.fileURLs.isEmpty
            }) == true
        let hasImageData =
            register.kind == .image
            || snapshot?.items.contains(where: { item in
                item.hasImageData || item.kind == .image
            }) == true
        let hasAttachments =
            snapshot?.items.contains(where: \.containsInlineAttachments) == true
        let isLocalOnly =
            hasImageData || hasFileData || hasAttachments || register.localPayload != nil
            || snapshot?.containsLocalOnlyContent == true
        return .object([
            "id": .string(register.id.uuidString),
            "kind": .string(register.kind.rawValue),
            "text": .string(text),
            "urls": .array(urls.map { .string($0) }),
            "file_names": .array(fileNames.map { .string($0) }),
            "source_app": .object([
                "bundle_id": .stringOrNull(register.sourceAppBundleID),
                "name": .stringOrNull(register.sourceAppName),
            ]),
            "putboard": putboard,
            "capture_time": iso8601(register.captureTime),
            "entry_time": iso8601(register.entryTime),
            "is_local_only": .bool(isLocalOnly),
            "has_image_data": .bool(hasImageData),
            "has_file_data": .bool(hasFileData),
        ])
    }

    static func plainText(for register: RegisterSnapshot) -> String {
        plainText(for: register, snapshot: register.capturedSnapshot)
    }

    private static func plainText(
        for register: RegisterSnapshot,
        snapshot: PasteboardSnapshot?
    ) -> String {
        if let text = register.text, !text.isEmpty { return text }
        if let snapshot, let projection = snapshot.plainTextProjection {
            return projection
        }
        if let metadata = register.localMetadata, !metadata.files.isEmpty {
            return metadata.fileDisplayNames.joined(separator: "\n")
        }
        return register.text ?? ""
    }

    private static func nonFileURLs(
        for register: RegisterSnapshot,
        snapshot: PasteboardSnapshot?
    ) -> [String] {
        var urls: [String] = []
        var seen = Set<String>()
        func append(_ raw: String?) {
            guard let raw else { return }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            urls.append(trimmed)
        }
        if let snapshot {
            for item in snapshot.items {
                for representation in item.representations
                where PasteboardTypeName.nonFileURLTypes.contains(representation.type) {
                    if let url = PasteboardItemSnapshot.parseURL(representation.data),
                        !url.isFileURL
                    {
                        append(url.absoluteString)
                    }
                }
                if let fallback = item.plainTextFallback,
                    RegisterKindClassifier.isSingleAbsoluteURL(fallback)
                {
                    append(fallback)
                }
            }
        }
        if urls.isEmpty, register.kind == .link, let text = register.text,
            RegisterKindClassifier.isSingleAbsoluteURL(text)
        {
            append(text)
        }
        return urls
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
                    "items": PutMCPToolService.putboardSummarySchema(),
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
        outputSchema: PutMCPToolService.registerListOutputSchema()
    )

    private static let getRegisterDefinition = MCPToolDefinition(
        name: MCPToolNames.getRegister,
        description:
            "Read one accessible Register's full text and metadata without image or file bytes.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "id": .object([
                    "type": .string("string"),
                    "format": .string("uuid"),
                    "description": .string("UUID of the accessible Register to read."),
                ])
            ]),
            "required": .array([.string("id")]),
            "additionalProperties": .bool(false),
        ]),
        outputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "id": .object(["type": .string("string")]),
                "kind": .object([
                    "type": .string("string"),
                    "enum": .array(RegisterKind.allCases.map { .string($0.rawValue) }),
                ]),
                "text": .object(["type": .string("string")]),
                "urls": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                ]),
                "file_names": .object([
                    "type": .string("array"),
                    "items": .object(["type": .string("string")]),
                ]),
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
                    "required": .array([.string("bundle_id"), .string("name")]),
                ]),
                "putboard": PutMCPToolService.putboardSummarySchema(),
                "capture_time": .object([
                    "type": .array([.string("string"), .string("null")])
                ]),
                "entry_time": .object([
                    "type": .array([.string("string"), .string("null")])
                ]),
                "is_local_only": .object(["type": .string("boolean")]),
                "has_image_data": .object(["type": .string("boolean")]),
                "has_file_data": .object(["type": .string("boolean")]),
            ]),
            "required": .array([
                .string("id"), .string("kind"), .string("text"), .string("urls"),
                .string("file_names"), .string("source_app"), .string("putboard"),
                .string("capture_time"), .string("entry_time"), .string("is_local_only"),
                .string("has_image_data"), .string("has_file_data"),
            ]),
        ])
    )

    private static let listRecentRegistersDefinition = MCPToolDefinition(
        name: MCPToolNames.listRecentRegisters,
        description:
            "List accessible Registers newest-entered first with optional Putboard, kind, "
            + "and limit filters. Never returns image or file bytes.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "putboard_id": .object([
                    "type": .string("string"),
                    "format": .string("uuid"),
                    "description": .string("Optional accessible Putboard UUID filter."),
                ]),
                "kind": .object([
                    "type": .string("string"),
                    "enum": .array(RegisterKind.allCases.map { .string($0.rawValue) }),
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
        outputSchema: PutMCPToolService.registerListOutputSchema()
    )

    private static let createPutboardDefinition = MCPToolDefinition(
        name: MCPToolNames.createPutboard,
        description:
            "Create a named, colored Putboard through the canonical store. "
            + "New Putboards are accessible and unlocked.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "name": .object([
                    "type": .string("string"),
                    "description": .string("Trimmed nonblank Putboard name."),
                ]),
                "color": .object([
                    "type": .string("string"),
                    "enum": .array(PutboardPalette.allCases.map { .string($0.rawValue) }),
                    "default": .string(PutboardRules.defaultColor.rawValue),
                    "description": .string("Optional Putboard palette color."),
                ]),
            ]),
            "required": .array([.string("name")]),
            "additionalProperties": .bool(false),
        ]),
        outputSchema: PutMCPToolService.putboardSummarySchema()
    )

    private static let moveRegisterDefinition = MCPToolDefinition(
        name: MCPToolNames.moveRegister,
        description:
            "Move an accessible Register to an accessible Putboard. Locked source or destination "
            + "Putboards are rejected.",
        inputSchema: .object([
            "type": .string("object"),
            "properties": .object([
                "register_id": .object([
                    "type": .string("string"),
                    "format": .string("uuid"),
                    "description": .string("Accessible Register UUID."),
                ]),
                "putboard_id": .object([
                    "type": .string("string"),
                    "format": .string("uuid"),
                    "description": .string("Accessible destination Putboard UUID."),
                ]),
            ]),
            "required": .array([.string("register_id"), .string("putboard_id")]),
            "additionalProperties": .bool(false),
        ]),
        outputSchema: PutMCPToolService.registerSummarySchema()
    )

    private static func registerSummarySchema() -> MCPJSONValue {
        .object([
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
                "putboard": putboardSummarySchema(),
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
        ])
    }

    private static func putboardSummarySchema() -> MCPJSONValue {
        .object([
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
        ])
    }

    private static func registerListOutputSchema() -> MCPJSONValue {
        .object([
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
                            "putboard": putboardSummarySchema(),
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
    }

    /// Reserved for write tools added by later tickets; reads never mutate state.
    func noteStoreMutated() {
        onStoreMutated()
    }
}
