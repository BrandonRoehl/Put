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
		onRequest:
			@escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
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
