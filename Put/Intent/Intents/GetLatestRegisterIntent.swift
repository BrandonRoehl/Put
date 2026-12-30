import AppIntents
import Foundation

/// Returns the newest matching accessible Register as a Register entity, or no result.
nonisolated struct GetLatestRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Register"
    static let description = IntentDescription(
        "Returns the newest matching Register from Put, optionally filtered by kind or Putboard.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "clipboard", "latest"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$putboard,
            .hasAnyValue,
            {
                Summary("Get latest \(\.$kind) Register from \(\.$putboard)")
            },
            otherwise: {
                Summary("Get latest \(\.$kind) Register")
            }
        )
    }

    @Parameter(title: "Kind", default: .any)
    var kind: RegisterKindOption

    @Parameter(title: "Putboard")
    var putboard: PutboardEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity?> {
        let kind = kind
        let putboard = putboard
        let entity = try await MainActor.run {
            try Self.resolve(
                kind: kind,
                putboard: putboard,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        kind: RegisterKindOption,
        putboard: PutboardEntity?,
        services: PutAppServices
    ) throws -> RegisterEntity? {
        let service = try services.preparedIntentService()
        guard
            let register = try service.latestRegister(
                kind: kind.registerKind,
                putboardID: putboard?.id
            )
        else {
            return nil
        }
        guard let ownerID = register.putboardID else { return nil }
        let board = try service.accessiblePutboard(id: ownerID)
        return RegisterEntity(register: register, putboard: board)
    }
}
