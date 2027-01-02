import Foundation

extension PutMCPToolService {
	func moveRegister(
		arguments: [String: MCPJSONValue]
	) throws -> MCPJSONValue {
		try rejectUnexpectedArguments(
			arguments,
			allowed: ["register_id", "register_bin_id"]
		)
		let registerID = try requiredUUIDArgument("register_id", in: arguments)
		let destinationID = try requiredUUIDArgument(
			"register_bin_id",
			in: arguments
		)

		guard let register = try store.register(id: registerID),
			let sourceBoardID = register.registerBinID,
			try access.isRegisterBinAccessible(sourceBoardID, in: store)
		else {
			throw MCPToolServiceError.toolError("Register not found")
		}
		guard let destination = try store.registerBin(id: destinationID),
			try access.isRegisterBinAccessible(destinationID, in: store)
		else {
			throw MCPToolServiceError.toolError("Bin not found")
		}

		// Compute the post-move destination count before mutating so no read
		// after a committed move can turn success into an error.
		let destinationCountBefore = try store.registerCount(
			onRegisterBin: destinationID
		)
		let destinationCountAfter: Int
		if sourceBoardID == destinationID {
			destinationCountAfter = destinationCountBefore
		} else if destinationID == RegisterBinIdentifiers.clipboardHistory {
			let capacity = max(0, try store.historyCapacity())
			destinationCountAfter = min(destinationCountBefore + 1, capacity)
		} else {
			destinationCountAfter = destinationCountBefore + 1
		}

		let moveDate = now()
		let moved: RegisterSnapshot
		do {
			guard
				let snapshot = try store.moveRegister(
					id: registerID,
					toRegisterBin: destinationID,
					at: moveDate
				)
			else {
				throw MCPToolServiceError.toolError("Register not found")
			}
			moved = snapshot
		} catch let error as PutStoreError {
			throw mapStoreError(error)
		}
		let boardSummary = Self.registerBinSummary(
			destination,
			registerCount: destinationCountAfter
		)
		let summary = Self.registerSummary(moved, registerBin: boardSummary)
		noteStoreMutated()
		return summary
	}

	private func mapStoreError(_ error: PutStoreError) -> MCPToolServiceError {
		switch error {
		case .registerNotFound:
			return .toolError("Register not found")
		case .registerBinNotFound:
			return .toolError("Bin not found")
		case .invalidHistoryCapacity:
			return .toolError("Storage failure")
		}
	}
}
