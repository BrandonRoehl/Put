import Foundation
import Observation
import Security

nonisolated enum MCPTokenGenerator {
    static let byteCount = 32

    static func randomHex(byteCount: Int = MCPTokenGenerator.byteCount) -> String {
        let count = max(1, byteCount)
        var bytes = [UInt8](repeating: 0, count: count)
        let status = bytes.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, buffer.count, buffer.baseAddress!)
        }
        if status != errSecSuccess {
            var generator = SystemRandomNumberGenerator()
            bytes = (0..<count).map { _ in
                UInt8.random(in: UInt8.min...UInt8.max, using: &generator)
            }
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated enum MCPServerStatus: Equatable, Sendable {
    case off
    case running(port: Int)
    case portUnavailable
    case failed

    var label: String {
        switch self {
        case .off:
            "Off"
        case .running(let port):
            "Running at http://127.0.0.1:\(port)/mcp"
        case .portUnavailable:
            "Port unavailable"
        case .failed:
            "Server failed"
        }
    }

    var isError: Bool {
        self == .portUnavailable || self == .failed
    }
}

/// Owns MCP device-local settings, token lifecycle, status, and server lifecycle.
@Observable
@MainActor
final class MCPSettingsModel {
    private(set) var isEnabled: Bool
    private(set) var port: Int
    private(set) var token: String
    private(set) var status: MCPServerStatus = .off
    private(set) var portErrorMessage: String?
    private(set) var serverErrorMessage: String?

    @ObservationIgnored private let store: any PutStore
    @ObservationIgnored private let listener: any MCPListening
    @ObservationIgnored private let tokenGenerator: () -> String
    @ObservationIgnored private let rpcHandler: MCPJSONRPCHandler
    @ObservationIgnored private let toolService: PutMCPToolService
    @ObservationIgnored private var didRestore = false
    @ObservationIgnored private var operationGeneration = 0
    @ObservationIgnored private var pendingStartTask: Task<MCPStartOutcome, Never>?

    init(
        store: any PutStore,
        listener: (any MCPListening)? = nil,
        access: (any RegisterBinAccessProviding)? = nil,
        tokenGenerator: @escaping () -> String = { MCPTokenGenerator.randomHex() },
        appVersion: String = MCPAppInfo.version,
        now: @escaping () -> Date = Date.init,
        onStoreMutated: @escaping () -> Void = {}
    ) {
        self.store = store
        self.listener = listener ?? MCPLoopbackListener()
        self.tokenGenerator = tokenGenerator
        let toolService = PutMCPToolService(
            store: store,
            access: access ?? LockedRegisterBinAccessProvider(),
            now: now,
            onStoreMutated: onStoreMutated
        )
        self.toolService = toolService
        self.rpcHandler = MCPJSONRPCHandler(toolService: toolService, appVersion: appVersion)
        self.isEnabled = (try? store.mcpEnabled()) ?? false
        self.port = (try? store.mcpPort()) ?? MCPServerDefaults.port
        self.token = (try? store.mcpToken()) ?? ""
        if self.isEnabled == false {
            self.status = .off
        }
    }

    var endpoint: String {
        "http://127.0.0.1:\(port)/mcp"
    }

    var sampleClientConfiguration: String {
        let tokenValue = token.isEmpty ? "<token>" : token
        let configuration: [String: Any] = [
            "mcpServers": [
                "put": [
                    "type": "http",
                    "url": endpoint,
                    "headers": [
                        "Authorization": "Bearer \(tokenValue)"
                    ],
                ]
            ]
        ]
        guard
            let data = try? JSONSerialization.data(
                withJSONObject: configuration,
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
        else {
            return "{}"
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Restores a persisted ON server once at launch without starting when OFF.
    func restoreIfNeeded() async {
        guard !didRestore else { return }
        didRestore = true
        guard isEnabled else {
            status = .off
            return
        }
        ensureToken()
        operationGeneration += 1
        let generation = operationGeneration
        await activate(port: port, generation: generation)
    }

    func setEnabled(_ enabled: Bool) async {
        didRestore = true
        if !enabled {
            operationGeneration += 1
            pendingStartTask?.cancel()
            pendingStartTask = nil
            isEnabled = false
            try? store.setMCPEnabled(false)
            listener.stop()
            status = .off
            portErrorMessage = nil
            serverErrorMessage = nil
            return
        }
        guard !isEnabled else {
            if status == .off {
                operationGeneration += 1
                let generation = operationGeneration
                ensureToken()
                await activate(port: port, generation: generation)
            }
            return
        }
        isEnabled = true
        try? store.setMCPEnabled(true)
        ensureToken()
        operationGeneration += 1
        let generation = operationGeneration
        await activate(port: port, generation: generation)
    }

    @discardableResult
    func applyPortText(_ text: String) async -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed) else {
            portErrorMessage =
                "Port must be between \(MCPServerDefaults.minPort) "
                + "and \(MCPServerDefaults.maxPort)."
            return false
        }
        return await setPort(value)
    }

    @discardableResult
    func setPort(_ newPort: Int) async -> Bool {
        guard MCPPortRules.isValid(newPort) else {
            portErrorMessage =
                "Port must be between \(MCPServerDefaults.minPort) "
                + "and \(MCPServerDefaults.maxPort)."
            return false
        }
        portErrorMessage = nil
        serverErrorMessage = nil
        guard newPort != port else { return true }
        guard isEnabled else {
            do {
                try store.setMCPPort(newPort)
            } catch {
                serverErrorMessage = "Could not save the MCP port."
                return false
            }
            port = newPort
            status = .off
            return true
        }

        let previous = port
        operationGeneration += 1
        let generation = operationGeneration
        pendingStartTask?.cancel()
        pendingStartTask = nil
        let outcome = await startListener(port: newPort, generation: generation)
        guard generation == operationGeneration else { return false }
        switch outcome {
        case .connected(let boundPort):
            do {
                try store.setMCPPort(newPort)
            } catch {
                port = previous
                try? store.setMCPPort(previous)
                portErrorMessage = "Could not save the MCP port. Kept port \(previous)."
                await restorePreviousPort(previous, generation: generation)
                return false
            }
            port = newPort
            status = .running(port: Int(boundPort))
            serverErrorMessage = nil
            return true
        case .cancelled:
            return false
        case .unavailable, .failed:
            port = previous
            try? store.setMCPPort(previous)
            if case .unavailable = outcome {
                portErrorMessage =
                    "Port \(newPort) is unavailable. Kept port \(previous)."
            } else {
                portErrorMessage =
                    "The server could not start on port \(newPort). Kept port \(previous)."
            }
            await restorePreviousPort(previous, generation: generation)
            return false
        }
    }

    private func restorePreviousPort(_ previous: Int, generation: Int) async {
        let rollbackOutcome = await startListener(port: previous, generation: generation)
        guard generation == operationGeneration else { return }
        switch rollbackOutcome {
        case .connected(let boundPort):
            status = .running(port: Int(boundPort))
        case .unavailable:
            status = .portUnavailable
            serverErrorMessage = "Port \(previous) is unavailable."
        case .failed:
            status = .failed
            serverErrorMessage = "The MCP server could not start."
        case .cancelled:
            break
        }
    }

    /// Replaces the bearer token immediately; existing clients are rejected on the next request.
    func regenerateToken() {
        let newToken = tokenGenerator()
        token = newToken
        try? store.setMCPToken(newToken)
    }

    /// Stops the listener on application termination without changing the persisted enable state.
    func stopForTermination() {
        operationGeneration += 1
        pendingStartTask?.cancel()
        pendingStartTask = nil
        listener.stop()
        status = .off
    }

    /// HTTP request seam used by the loopback listener and boundary tests.
    func handleHTTPRequest(_ request: MCPHTTPRequest) async -> MCPHTTPResponse {
        await MCPHTTPRequestProcessor.respond(
            to: request,
            token: token,
            handler: rpcHandler
        )
    }

    private func ensureToken() {
        guard token.isEmpty else { return }
        regenerateToken()
    }

    private func activate(port: Int, generation: Int) async {
        let outcome = await startListener(port: port, generation: generation)
        guard generation == operationGeneration else { return }
        switch outcome {
        case .connected(let boundPort):
            status = .running(port: Int(boundPort))
            serverErrorMessage = nil
        case .unavailable:
            status = .portUnavailable
            serverErrorMessage = "Port \(port) is unavailable."
        case .failed:
            status = .failed
            serverErrorMessage = "The MCP server could not start."
        case .cancelled:
            break
        }
    }

    private func startListener(port: Int, generation: Int) async -> MCPStartOutcome {
        listener.stop()
        let listener = self.listener
        let onRequest: @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse = {
            [weak self] request in
            guard let self else {
                return MCPHTTPResponse.text("Service Unavailable", status: 503)
            }
            return await self.handleHTTPRequest(request)
        }
        let task = Task { @MainActor in
            do {
                let boundPort = try await listener.start(
                    port: UInt16(port),
                    onRequest: onRequest
                )
                return MCPStartOutcome.connected(boundPort: boundPort)
            } catch is CancellationError {
                return MCPStartOutcome.cancelled
            } catch let error as MCPListenerError {
                switch error {
                case .portUnavailable:
                    return MCPStartOutcome.unavailable
                case .serverFailed:
                    return MCPStartOutcome.failed
                }
            } catch {
                return MCPStartOutcome.failed
            }
        }
        pendingStartTask = task
        let outcome = await task.value
        if generation == operationGeneration {
            pendingStartTask = nil
        }
        return outcome
    }
}

private nonisolated enum MCPStartOutcome: Sendable {
    case connected(boundPort: UInt16)
    case unavailable
    case failed
    case cancelled
}
