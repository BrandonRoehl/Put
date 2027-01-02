import Foundation
import Network

extension MCPLoopbackListener {
	static func readRequest(from connection: NWConnection) async throws
		-> MCPHTTPRequest
	{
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
					guard let parsed = MCPHTTPWire.parseRequestHead(headData)
					else {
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
			guard
				buffer.count <= MCPHTTPWire.maxHeaderBytes
					+ MCPHTTPWire.maxBodyBytes
			else {
				throw MCPHTTPWireError.requestTooLarge
			}
		}
	}

	private static func receiveChunk(from connection: NWConnection) async throws
		-> Data?
	{
		try await withCheckedThrowingContinuation {
			(continuation: CheckedContinuation<Data?, Error>) in
			connection.receive(
				minimumIncompleteLength: 1,
				maximumLength: 64 * 1024
			) {
				data,
				_,
				isComplete,
				error in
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

	static func send(
		_ response: MCPHTTPResponse,
		on connection: NWConnection
	) async throws {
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
				}
			)
		}
	}

	static func mapListenerError(_ error: Error) -> MCPListenerError {
		if let nwError = error as? NWError, case .posix(let code) = nwError {
			if code == .EADDRINUSE || code == .EACCES {
				return .portUnavailable
			}
		}
		return .serverFailed
	}
}
