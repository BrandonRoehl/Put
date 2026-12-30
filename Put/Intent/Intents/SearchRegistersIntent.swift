import AppIntents
import Foundation

/// Searches accessible Registers using Put's searchable-text rules.
nonisolated struct SearchRegistersIntent: AppIntent {
    static let title: LocalizedStringResource = "Search Registers"
    static let description = IntentDescription(
        "Searches accessible Registers by text, optionally filtered by Putboard or kind.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "search", "clipboard"],
        resultValueName: "Registers"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$putboard,
            .hasAnyValue,
            {
                Summary("Search \(\.$kind) in \(\.$putboard) for \(\.$query) up to \(\.$limit)")
            },
            otherwise: {
                Summary("Search all \(\.$kind) Registers for \(\.$query), limit \(\.$limit)")
            }
        )
    }

    @Parameter(title: "Query")
    var query: String

    @Parameter(title: "Putboard")
    var putboard: PutboardEntity?

    @Parameter(title: "Kind", default: .any)
    var kind: RegisterKindOption

    @Parameter(title: "Limit", default: 10, inclusiveRange: (1, 50))
    var limit: Int

    func perform() async throws -> some IntentResult & ReturnsValue<[RegisterEntity]> {
        let query = query
        let putboard = putboard
        let kind = kind
        let limit = limit
        let entities = try await MainActor.run {
            try Self.resolve(
                query: query,
                putboard: putboard,
                kind: kind,
                limit: limit,
                services: PutAppServices.shared
            )
        }
        return .result(value: entities)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        query: String,
        putboard: PutboardEntity?,
        kind: RegisterKindOption,
        limit: Int = PutIntentService.defaultSearchLimit,
        services: PutAppServices
    ) throws -> [RegisterEntity] {
        let service = try services.preparedIntentService()
        let registers = try service.searchRegisters(
            query: query,
            kind: kind.registerKind,
            putboardID: putboard?.id,
            limit: limit
        )
        let boardsByID = Dictionary(
            uniqueKeysWithValues: try service.accessiblePutboards().map { ($0.id, $0) }
        )
        return registers.compactMap { register in
            guard let ownerID = register.putboardID, let board = boardsByID[ownerID] else {
                return nil
            }
            return RegisterEntity(register: register, putboard: board)
        }
    }
}
