import AppIntents
import Foundation

/// Searches accessible Registers using Put's searchable-text rules.
nonisolated struct SearchRegistersIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Registers"
    static let description = IntentDescription(
        "Searches accessible Registers by text, optionally filtered by Bin or kind.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "search", "clipboard"],
        resultValueName: "Registers"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$registerBin,
            .hasAnyValue,
            {
                Summary("Search \(\.$kind) in \(\.$registerBin) for \(\.$query) up to \(\.$limit)")
            },
            otherwise: {
                Summary("Search all \(\.$kind) Registers for \(\.$query), limit \(\.$limit)")
            }
        )
    }

    @Parameter(title: "Query")
    var query: String

    @Parameter(title: "Bin")
    var registerBin: RegisterBinEntity?

    @Parameter(title: "Kind", default: .any)
    var kind: RegisterKindOption

    @Parameter(title: "Limit", default: 10, inclusiveRange: (1, 50))
    var limit: Int

    func perform() async throws -> some IntentResult & ReturnsValue<[RegisterEntity]> {
        let query = query
        let registerBin = registerBin
        let kind = kind
        let limit = limit
        let entities = try await Self.resolve(
            query: query,
            registerBin: registerBin,
            kind: kind,
            limit: limit,
            services: PutAppServices.shared
        )
        return .result(value: entities)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        query: String,
        registerBin: RegisterBinEntity?,
        kind: RegisterKindOption,
        limit: Int = PutIntentService.defaultSearchLimit,
        services: PutAppServices
    ) async throws -> [RegisterEntity] {
        let service = try services.preparedIntentService()
        let registers = try await service.searchRegisters(
            query: query,
            kind: kind.registerKind,
            registerBinID: registerBin?.id,
            limit: limit
        )
        let boardsByID = Dictionary(
            uniqueKeysWithValues: try service.accessibleRegisterBins().map { ($0.id, $0) }
        )
        return registers.compactMap { register in
            guard let ownerID = register.registerBinID, let board = boardsByID[ownerID] else {
                return nil
            }
            return RegisterEntity(register: register, registerBin: board)
        }
    }
}
