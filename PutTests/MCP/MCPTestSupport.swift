import Foundation
import Testing

@testable import Put

@MainActor
final class FakeMCPListener: MCPListening {
    struct StartCall {
        let port: UInt16
        let onRequest: @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
    }

    private(set) var starts: [StartCall] = []
    private(set) var stopCount = 0
    var failPorts: Set<UInt16> = []
    var serverFailedPorts: Set<UInt16> = []
    var failure: MCPListenerError?
    var gate: AsyncSignalGate?
    private var startWaiters: [CheckedContinuation<Void, Never>] = []

    var startedPorts: [UInt16] {
        starts.map(\.port)
    }

    var lastOnRequest: (@MainActor (MCPHTTPRequest) async -> MCPHTTPResponse)? {
        starts.last?.onRequest
    }

    @discardableResult
    func start(
        port: UInt16,
        onRequest: @escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
    ) async throws -> UInt16 {
        starts.append(StartCall(port: port, onRequest: onRequest))
        let waiters = startWaiters
        startWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
        if let gate {
            await gate.wait()
        }
        if failPorts.contains(port) {
            throw MCPListenerError.portUnavailable
        }
        if serverFailedPorts.contains(port) {
            throw MCPListenerError.serverFailed
        }
        if let failure {
            throw failure
        }
        return port
    }

    func stop() {
        stopCount += 1
    }

    func waitForStartCount(_ count: Int) async {
        while starts.count < count {
            await withCheckedContinuation { continuation in
                startWaiters.append(continuation)
            }
        }
    }

    func respond(
        method: String = "POST",
        path: String = "/mcp",
        token: String? = nil,
        body: Data = Data()
    ) async -> MCPHTTPResponse? {
        var headers: [String: String] = [:]
        if let token {
            headers["Authorization"] = "Bearer \(token)"
        }
        let request = MCPHTTPRequest(
            method: method,
            path: path,
            headers: headers,
            body: body
        )
        return await lastOnRequest?(request)
    }
}

@MainActor
final class AsyncSignalGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var isOpen = false

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func open() {
        isOpen = true
        continuation?.resume()
        continuation = nil
    }
}

@MainActor
final class SpyMCPToolService: MCPToolServicing {
    var toolDefinitions: [MCPToolDefinition] = []
    private(set) var callCount = 0

    func callTool(
        name: String,
        arguments: [String: MCPJSONValue]
    ) throws -> MCPJSONValue {
        callCount += 1
        return .object([:])
    }
}

enum MCPTestSupport {
    static let base = CaptureTestSupport.baseTime

    static func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    static func data(_ value: MCPJSONValue) throws -> Data {
        try MCPJSONCoding.encode(value)
    }

    static func objectData(_ object: [String: MCPJSONValue]) throws -> Data {
        try MCPJSONCoding.encode(MCPJSONValue.object(object))
    }

    static func requestBody(
        id: MCPJSONValue? = .integer(1),
        method: String,
        params: MCPJSONValue? = nil
    ) -> MCPJSONValue {
        var object: [String: MCPJSONValue] = [
            "jsonrpc": .string("2.0"),
            "method": .string(method),
        ]
        if let id { object["id"] = id }
        if let params { object["params"] = params }
        return .object(object)
    }

    static func decode(_ response: MCPHTTPResponse) throws -> MCPJSONValue {
        try MCPJSONCoding.decode(MCPJSONValue.self, from: response.body)
    }

    static func responseObject(_ response: MCPHTTPResponse) throws -> [String: MCPJSONValue] {
        try #require(try decode(response).objectValue)
    }

    static func saveRegister(
        id: UUID = UUID(),
        boardID: UUID,
        kind: RegisterKind = .text,
        text: String? = nil,
        sourceBundleID: String? = nil,
        sourceAppName: String? = nil,
        snapshotPayload: Data? = nil,
        localPayload: Data? = nil,
        localMetadataPayload: Data? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        in store: any PutStore
    ) throws -> RegisterSnapshot {
        let capture = captureTime ?? base
        let entry = entryTime ?? capture
        let register = RegisterSnapshot(
            id: id,
            registerBinID: boardID,
            kind: kind,
            text: text,
            sourceAppBundleID: sourceBundleID,
            sourceAppName: sourceAppName,
            snapshotPayload: snapshotPayload,
            localPayload: localPayload,
            localMetadataPayload: localMetadataPayload,
            isSyncEligible: kind.supportsSync && localPayload == nil,
            captureTime: capture,
            entryTime: entry,
            updatedAt: entry
        )
        try store.saveRegister(register)
        return register
    }

    static func saveBoard(
        id: UUID = UUID(),
        name: String,
        color: RegisterBinPalette = .gray,
        order: Int,
        in store: any PutStore
    ) throws -> RegisterBinSnapshot {
        let board = RegisterBinSnapshot(
            id: id,
            name: name,
            colorName: color.rawValue,
            orderIndex: order,
            updatedAt: base
        )
        try store.saveRegisterBin(board)
        return board
    }
}
