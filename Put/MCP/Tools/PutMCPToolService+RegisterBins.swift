import Foundation

extension PutMCPToolService {
	func listRegisterBins(
		arguments: [String: MCPJSONValue]
	) throws -> MCPJSONValue {
		try rejectUnexpectedArguments(arguments, allowed: [])
		let boards = try accessibleBoards()
		let summaries = try boardSummaryMap(for: boards)
		let values = boards.compactMap { summaries[$0.id] }
		return .object(["registerBins": .array(values)])
	}

	func createRegisterBin(
		arguments: [String: MCPJSONValue]
	) throws -> MCPJSONValue {
		try rejectUnexpectedArguments(arguments, allowed: ["name", "color"])
		let rawName = try requiredStringArgument("name", in: arguments)
		guard let name = RegisterBinRules.normalizedName(rawName) else {
			throw MCPToolServiceError.toolError("Name cannot be blank")
		}
		let color = try paletteArgument(in: arguments)
		let board = try store.createRegisterBin(
			name: name,
			color: color,
			at: now()
		)
		let summary = Self.registerBinSummary(board, registerCount: 0)
		noteStoreMutated()
		return summary
	}

	func accessibleBoards() throws -> [RegisterBinSnapshot] {
		let boards = try access.accessibleRegisterBins(in: store)
		return boards.sorted { StorageSnapshotSorting.boards($0, $1) }
	}

	func boardSummaryMap(
		for boards: [RegisterBinSnapshot]
	) throws -> [UUID: MCPJSONValue] {
		var summaries: [UUID: MCPJSONValue] = [:]
		for board in boards {
			let count = try store.registerCount(onRegisterBin: board.id)
			summaries[board.id] = Self.registerBinSummary(
				board,
				registerCount: count
			)
		}
		return summaries
	}
}
