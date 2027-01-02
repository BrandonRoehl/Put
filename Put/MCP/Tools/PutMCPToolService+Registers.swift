import Foundation

extension PutMCPToolService {
	func searchRegisters(
		arguments: [String: MCPJSONValue]
	) async throws -> MCPJSONValue {
		try rejectUnexpectedArguments(
			arguments,
			allowed: ["query", "register_bin_id", "kind", "limit"]
		)
		let query = try stringArgument("query", in: arguments) ?? ""
		return try await registerList(arguments, query: query)
	}

	func getRegister(
		arguments: [String: MCPJSONValue]
	) throws -> MCPJSONValue {
		try rejectUnexpectedArguments(arguments, allowed: ["id"])
		guard let id = try uuidArgument("id", in: arguments) else {
			throw MCPToolServiceError.invalidParams("id is required")
		}
		let boards = try accessibleBoards()
		guard let register = try store.register(id: id),
			let boardID = register.registerBinID,
			let board = boards.first(where: { $0.id == boardID })
		else {
			throw MCPToolServiceError.toolError("Register not found")
		}
		let count = try store.registerCount(onRegisterBin: board.id)
		let registerBin = Self.registerBinSummary(board, registerCount: count)
		return Self.registerDetail(register, registerBin: registerBin)
	}

	func listRecentRegisters(
		arguments: [String: MCPJSONValue]
	) async throws -> MCPJSONValue {
		try rejectUnexpectedArguments(
			arguments,
			allowed: ["register_bin_id", "kind", "limit"]
		)
		return try await registerList(arguments, query: "")
	}

	private func registerList(
		_ arguments: [String: MCPJSONValue],
		query: String
	) async throws -> MCPJSONValue {
		let requestedBoardID = try uuidArgument(
			"register_bin_id",
			in: arguments
		)
		let kind = try kindArgument(in: arguments)
		let limit = try limitArgument(in: arguments)

		let boards = try accessibleBoards()
		let targetBoards: [RegisterBinSnapshot]
		if let requestedBoardID {
			guard let board = boards.first(where: { $0.id == requestedBoardID })
			else {
				throw MCPToolServiceError.toolError("Bin not found")
			}
			targetBoards = [board]
		} else {
			targetBoards = boards
		}
		let boardIDs = Set(targetBoards.map(\.id))
		let request = RegisterSearchRequest(
			scope: .unordered(boardIDs),
			query: query,
			kind: kind,
			limit: limit
		)
		let registers = try await store.registerMatches(request)
		try Task.checkCancellation()
		let owners = Set(registers.compactMap(\.registerBinID))
		let current = try accessibleBoards().filter {
			boardIDs.contains($0.id) && owners.contains($0.id)
		}
		let boardSummaries = try boardSummaryMap(for: current)
		var results: [MCPJSONValue] = []
		results.reserveCapacity(registers.count)
		for register in registers {
			guard let boardID = register.registerBinID,
				let board = boardSummaries[boardID]
			else {
				continue
			}
			results.append(Self.registerSummary(register, registerBin: board))
		}
		return .object(["registers": .array(results)])
	}
}
