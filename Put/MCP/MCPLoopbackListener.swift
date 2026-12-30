import Foundation
import Network

nonisolated enum MCPListenerError: Error, Equatable, Sendable {
    case portUnavailable
    case serverFailed
}

@MainActor
protocol MCPListening: AnyObject {
    @discardableResult
    func start(
        port: UInt16,
        onRequest: @escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
    ) async throws -> UInt16
    func stop()
}

/// Loopback-only HTTP listener using Network.framework. Binds exclusively to
/// `127.0.0.1`; parsing, auth, and JSON-RPC dispatch are delegated to the
/// request processor and handler.
@MainActor
final class MCPLoopbackListener: MCPListening {
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]
    private var connectionTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var startContinuation: CheckedContinuation<UInt16, Error>?
    private var requestedPort: UInt16 = 0
    private var onRequest: (@MainActor (MCPHTTPRequest) async -> MCPHTTPResponse)?

    deinit {
        listener?.cancel()
    }

    @discardableResult
    func start(
        port: UInt16,
        onRequest: @escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
    ) async throws -> UInt16 {
        try Task.checkCancellation()
        stop()
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let endpointPort = NWEndpoint.Port(rawValue: port) ?? .any
        parameters.requiredLocalEndpoint = .hostPort(
            host: .ipv4(.loopback),
            port: endpointPort
        )
        let listener: NWListener
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw Self.mapListenerError(error)
        }
        self.listener = listener
        self.onRequest = onRequest
        requestedPort = port
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor [weak self] in
                self?.accept(connection)
            }
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                startContinuation = continuation
                listener.stateUpdateHandler = { [weak self] state in
                    Task { @MainActor [weak self] in
                        self?.handleListenerState(state)
                    }
                }
                listener.start(queue: .main)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.stop()
            }
        }
    }

    func stop() {
        listener?.stateUpdateHandler = nil
        listener?.newConnectionHandler = nil
        listener?.cancel()
        listener = nil
        onRequest = nil
        if let continuation = startContinuation {
            startContinuation = nil
            continuation.resume(throwing: CancellationError())
        }
        for task in connectionTasks.values {
            task.cancel()
        }
        connectionTasks.removeAll()
        for connection in connections.values {
            connection.cancel()
        }
        connections.removeAll()
    }

    private func handleListenerState(_ state: NWListener.State) {
        switch state {
        case .ready:
            guard let continuation = startContinuation else { return }
            startContinuation = nil
            let boundPort = listener?.port?.rawValue ?? requestedPort
            continuation.resume(returning: boundPort)
        case .failed(let error):
            listener?.stateUpdateHandler = nil
            listener?.newConnectionHandler = nil
            listener?.cancel()
            listener = nil
            onRequest = nil
            if let continuation = startContinuation {
                startContinuation = nil
                continuation.resume(throwing: Self.mapListenerError(error))
            }
        case .cancelled:
            if let continuation = startContinuation {
                startContinuation = nil
                continuation.resume(throwing: CancellationError())
            }
        default:
            break
        }
    }

    private func accept(_ connection: NWConnection) {
        guard listener != nil else {
            connection.cancel()
            return
        }
        let identifier = ObjectIdentifier(connection)
        connections[identifier] = connection
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                Task { @MainActor [weak self] in
                    self?.closeConnection(identifier)
                }
            default:
                break
            }
        }
        connection.start(queue: .main)
        let task = Task { @MainActor [weak self] in
            guard let self else {
                connection.cancel()
                return
            }
            await self.serve(connection, identifier: identifier)
        }
        connectionTasks[identifier] = task
    }

    private func serve(_ connection: NWConnection, identifier: ObjectIdentifier) async {
        defer {
            connection.cancel()
            closeConnection(identifier)
        }
        do {
            let request = try await Self.readRequest(from: connection)
            let response =
                await onRequest?(request)
                ?? MCPHTTPResponse.text("Service Unavailable", status: 503)
            try await Self.send(response, on: connection)
        } catch {
            // Close silently on malformed or disconnected requests.
        }
    }

    private func closeConnection(_ identifier: ObjectIdentifier) {
        connections.removeValue(forKey: identifier)?.cancel()
        connectionTasks.removeValue(forKey: identifier)?.cancel()
    }

    private static func readRequest(from connection: NWConnection) async throws -> MCPHTTPRequest {
        var buffer = Data()
        var head: MCPHTTPRequestHead?
        var bodyStart = 0
        while true {
            try Task.checkCancellation()
            let chunk = try await receiveChunk(from: connection)
            if let chunk, !chunk.isEmpty {
                buffer.append(chunk)
            }
            if head == nil {
                if let range = buffer.range(of: MCPHTTPWire.headerDelimiter) {
                    guard range.lowerBound <= MCPHTTPWire.maxHeaderBytes else {
                        throw MCPHTTPWireError.headerTooLarge
                    }
                    let headData = buffer.subdata(in: 0..<range.lowerBound)
                    guard let parsed = MCPHTTPWire.parseRequestHead(headData) else {
                        throw MCPHTTPWireError.invalidRequest
                    }
                    head = parsed
                    bodyStart = range.upperBound
                } else if buffer.count > MCPHTTPWire.maxHeaderBytes {
                    throw MCPHTTPWireError.headerTooLarge
                }
            }
            if let head {
                let expected = bodyStart + head.contentLength
                if buffer.count >= expected {
                    let body = buffer.subdata(in: bodyStart..<expected)
                    return MCPHTTPRequest(
                        method: head.method,
                        path: head.path,
                        headers: head.headers,
                        body: body
                    )
                }
            }
            if chunk == nil {
                throw MCPHTTPWireError.incompleteRequest
            }
            guard buffer.count <= MCPHTTPWire.maxHeaderBytes + MCPHTTPWire.maxBodyBytes else {
                throw MCPHTTPWireError.requestTooLarge
            }
        }
    }

    private static func receiveChunk(from connection: NWConnection) async throws -> Data? {
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Data?, Error>) in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
                data, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, !data.isEmpty {
                    continuation.resume(returning: data)
                } else if isComplete {
                    continuation.resume(returning: nil)
                } else {
                    continuation.resume(returning: Data())
                }
            }
        }
    }

    private static func send(_ response: MCPHTTPResponse, on connection: NWConnection) async throws
    {
        let data = MCPHTTPWire.serializeResponse(response)
        try await withCheckedThrowingContinuation {
            (continuation: CheckedContinuation<Void, Error>) in
            connection.send(
                content: data,
                completion: .contentProcessed { error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                })
        }
    }

    private static func mapListenerError(_ error: Error) -> MCPListenerError {
        if let nwError = error as? NWError, case .posix(let code) = nwError {
            if code == .EADDRINUSE || code == .EACCES {
                return .portUnavailable
            }
        }
        return .serverFailed
    }
}

nonisolated private enum MCPHTTPWireError: Error {
    case invalidRequest
    case headerTooLarge
    case requestTooLarge
    case incompleteRequest
}
