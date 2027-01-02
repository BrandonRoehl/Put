import Foundation

extension PutIntentService {
	/// Newest accessible Register, optionally filtered by kind and RegisterBin.
	///
	/// Highest `entryTime` wins; deterministic ties break by RegisterBin order and
	/// then `id.uuidString` ascending. A requested RegisterBin is validated first so a
	/// missing or locked RegisterBin surfaces an error instead of falling back.
	func latestRegister(
		kind: RegisterKind? = nil,
		registerBinID: UUID? = nil
	) async throws -> RegisterSnapshot? {
		let boards: [RegisterBinSnapshot]
		if let registerBinID {
			boards = [try accessibleRegisterBin(id: registerBinID)]
		} else {
			boards = try accessibleRegisterBins()
		}
		guard !boards.isEmpty else { return nil }

		let matches = try await accessibleMatches(
			boards: boards,
			kind: kind,
			limit: 1
		)
		return matches.first
	}

	/// Accessible Registers matching the existing case- and diacritic-insensitive
	/// search semantics, in the same deterministic newest-first order as `latestRegister`.
	/// Callers that only need a bounded result set pass their limit through so storage
	/// can avoid preview reads for non-winning rows.
	func matchingRegisters(
		matching query: String,
		limit: Int = .max
	) async throws -> [RegisterSnapshot] {
		let boards = try accessibleRegisterBins()
		guard !boards.isEmpty else { return [] }
		return try await accessibleMatches(
			boards: boards,
			kind: nil,
			matching: query,
			limit: limit
		)
	}

	/// Searches accessible Registers with the existing searchable-text rules.
	///
	/// Results keep the deterministic newest-entered order: entry time descending,
	/// then RegisterBin order, then stable ID ascending. A requested RegisterBin is
	/// validated first so missing or locked RegisterBins surface a clear error instead
	/// of silently falling back. The limit defaults to 10 and is bounded to 0...50.
	func searchRegisters(
		query: String,
		kind: RegisterKind? = nil,
		registerBinID: UUID? = nil,
		limit: Int = PutIntentService.defaultSearchLimit
	) async throws -> [RegisterSnapshot] {
		let boards: [RegisterBinSnapshot]
		if let registerBinID {
			boards = [try accessibleRegisterBin(id: registerBinID)]
		} else {
			boards = try accessibleRegisterBins()
		}
		let boundedLimit = min(max(limit, 0), Self.maximumSearchLimit)
		guard !boards.isEmpty, boundedLimit > 0 else { return [] }
		let matches = try await accessibleMatches(
			boards: boards,
			kind: kind,
			matching: query,
			limit: boundedLimit
		)
		return matches
	}

	private func accessibleMatches(
		boards: [RegisterBinSnapshot],
		kind: RegisterKind?,
		matching query: String = "",
		limit: Int = .max
	) async throws -> [RegisterSnapshot] {
		let request = RegisterSearchRequest(
			scope: .ordered(boards.map(\.id)),
			query: query,
			kind: kind,
			limit: limit
		)
		let registers: [RegisterSnapshot]
		do {
			registers = try await store.registerMatches(request)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
		try Task.checkCancellation()
		let accessible = request.boardIDs.intersection(
			try accessibleRegisterBins().map(\.id)
		)
		return registers.filter { register in
			guard let owner = register.registerBinID else { return false }
			return accessible.contains(owner)
		}
	}
}
