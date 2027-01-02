@MainActor
protocol MCPListening: AnyObject {
	@discardableResult
	func start(
		port: UInt16,
		onRequest:
			@escaping @MainActor (MCPHTTPRequest) async -> MCPHTTPResponse
	) async throws -> UInt16
	func stop()
}
