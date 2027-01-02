import Foundation
import Network

extension MCPLoopbackListener {
	func accept(_ connection: NWConnection) {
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

	private func serve(
		_ connection: NWConnection,
		identifier: ObjectIdentifier
	) async {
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
}
