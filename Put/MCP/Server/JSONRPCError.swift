nonisolated struct JSONRPCError: Error {
	let code: MCPJSONRPCErrorCode
	let message: String
}
