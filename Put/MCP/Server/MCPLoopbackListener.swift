import Foundation
import Network

/// Loopback-only HTTP listener using Network.framework. Binds exclusively to
/// `127.0.0.1`; parsing, auth, and JSON-RPC dispatch are delegated to the
/// request processor and handler.
@MainActor
final class MCPLoopbackListener: MCPListening {
	var listener: NWListener?
	var connections: [ObjectIdentifier: NWConnection] = [:]
	var connectionTasks: [ObjectIdentifier: Task<Void, Never>] = [:]
	private var startContinuation: CheckedContinuation<UInt16, Error>?
	private var requestedPort: UInt16 = 0
	var onRequest: (@MainActor (MCPHTTPRequest) async -> MCPHTTPResponse)?

	deinit {
		listener?.cancel()
	}

	@discardableResult
	func start(
		port: UInt16,
		onRequest:
			@escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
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
		listener.newConnectionHandler = {
			[weak self, weak listener] connection in
			Task { @MainActor [weak self, weak listener] in
				guard let listener, self?.listener === listener else {
					connection.cancel()
					return
				}
				self?.accept(connection)
			}
		}
		return try await withTaskCancellationHandler {
			try await withCheckedThrowingContinuation { continuation in
				startContinuation = continuation
				listener.stateUpdateHandler = {
					[weak self, weak listener] state in
					Task { @MainActor [weak self, weak listener] in
						guard let listener, self?.listener === listener else {
							return
						}
						self?.handleListenerState(state)
					}
				}
				listener.start(queue: .main)
			}
		} onCancel: {
			Task { @MainActor [weak self, weak listener] in
				guard let listener, self?.listener === listener else { return }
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
}
