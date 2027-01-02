import AppIntents
import Foundation

/// Resolves accessible Registers by ID and searches accessible Registers with the
/// existing case- and diacritic-insensitive substring semantics.
nonisolated struct RegisterEntityQuery: EntityStringQuery {
	static let suggestedLimit = 20

	private let services: PutAppServices?
	private let intentService: PutIntentService?

	nonisolated init() {
		services = nil
		intentService = nil
	}

	nonisolated init(services: PutAppServices) {
		self.services = services
		intentService = nil
	}

	nonisolated init(intentService: PutIntentService) {
		services = nil
		self.intentService = intentService
	}

	func entities(for identifiers: [UUID]) async throws -> [RegisterEntity] {
		let service = try await MainActor.run { try resolveService() }
		return try await Self.entities(
			for: identifiers,
			service: service
		)
	}

	@MainActor
	private func resolveService() throws -> PutIntentService {
		if let intentService { return intentService }
		return try Self.preparedService(services)
	}

	@MainActor
	private static func entities(
		for identifiers: [UUID],
		service: PutIntentService
	) async throws -> [RegisterEntity] {
		let registers = try await service.accessibleRegisters(
			for: identifiers
		)
		guard !registers.isEmpty else { return [] }
		let boardsByID = Dictionary(
			uniqueKeysWithValues: try service.accessibleRegisterBins().map {
				($0.id, $0)
			}
		)
		return registers.compactMap { register in
			guard let ownerID = register.registerBinID,
				let board = boardsByID[ownerID]
			else {
				return nil
			}
			return RegisterEntity(register: register, registerBin: board)
		}
	}

	func entities(matching string: String) async throws -> [RegisterEntity] {
		let service = try await MainActor.run { try resolveService() }
		return try await Self.matches(
			string,
			service: service,
			limit: nil
		)
	}

	func suggestedEntities() async throws -> [RegisterEntity] {
		let service = try await MainActor.run { try resolveService() }
		return try await Self.matches(
			"",
			service: service,
			limit: Self.suggestedLimit
		)
	}

	@MainActor
	private static func matches(
		_ query: String,
		service: PutIntentService,
		limit: Int?
	) async throws -> [RegisterEntity] {
		let registers = try await service.matchingRegisters(
			matching: query,
			limit: limit ?? .max
		)
		return try entities(for: registers, service: service, limit: limit)
	}

	@MainActor
	private static func entities(
		for registers: [RegisterSnapshot],
		service: PutIntentService,
		limit: Int?
	) throws -> [RegisterEntity] {
		let boardsByID = Dictionary(
			uniqueKeysWithValues: try service.accessibleRegisterBins().map {
				($0.id, $0)
			}
		)
		let bounded = limit.map { Array(registers.prefix($0)) } ?? registers
		return bounded.compactMap { register in
			guard let ownerID = register.registerBinID,
				let board = boardsByID[ownerID]
			else {
				return nil
			}
			return RegisterEntity(register: register, registerBin: board)
		}
	}

	@MainActor
	private static func preparedService(_ services: PutAppServices?) throws
		-> PutIntentService
	{
		let resolved = services ?? PutAppServices.shared
		try resolved.prepare()
		return resolved.intentService
	}
}
