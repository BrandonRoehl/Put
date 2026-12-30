import AppIntents
import Foundation

/// Returns the newest matching accessible Register as a Register entity, or no result.
nonisolated struct GetLatestRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Latest Register"
    static let description = IntentDescription(
        "Returns the newest matching Register from Put, optionally filtered by kind or Bin.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "clipboard", "latest"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$registerBin,
            .hasAnyValue,
            {
                Summary("Get latest \(\.$kind) Register from \(\.$registerBin)")
            },
            otherwise: {
                Summary("Get latest \(\.$kind) Register")
            }
        )
    }

    @Parameter(title: "Kind", default: .any)
    var kind: RegisterKindOption

    @Parameter(title: "Bin")
    var registerBin: RegisterBinEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity?> {
        let kind = kind
        let registerBin = registerBin
        let entity = try await Self.resolve(
            kind: kind,
            registerBin: registerBin,
            services: PutAppServices.shared
        )
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        kind: RegisterKindOption,
        registerBin: RegisterBinEntity?,
        services: PutAppServices
    ) async throws -> RegisterEntity? {
        let service = try services.preparedIntentService()
        guard
            let register = try await service.latestRegister(
                kind: kind.registerKind,
                registerBinID: registerBin?.id
            )
        else {
            return nil
        }
        guard let ownerID = register.registerBinID else { return nil }
        let board = try service.accessibleRegisterBin(id: ownerID)
        return RegisterEntity(register: register, registerBin: board)
    }
}
