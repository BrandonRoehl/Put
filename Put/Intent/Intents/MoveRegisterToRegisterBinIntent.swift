import AppIntents
import Foundation

/// Moves an existing accessible Register to an accessible RegisterBin and returns
/// the updated Register entity. Locked RegisterBins are rejected as targets.
nonisolated struct MoveRegisterToRegisterBinIntent: AppIntent {
    static let title: LocalizedStringResource = "Move Register to Bin"
    static let description = IntentDescription(
        "Moves a Register to a Bin in Put.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "Bin", "move"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        Summary("Move \(\.$register) to \(\.$registerBin)")
    }

    @Parameter(title: "Register")
    var register: RegisterEntity

    @Parameter(title: "Bin")
    var registerBin: RegisterBinEntity

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let register = register
        let registerBin = registerBin
        let entity = try await MainActor.run {
            try Self.resolve(
                register: register,
                registerBin: registerBin,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        register: RegisterEntity,
        registerBin: RegisterBinEntity,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let moved = try service.moveRegister(
            id: register.id,
            toRegisterBin: registerBin.id,
            at: services.now()
        )
        guard let ownerID = moved.registerBinID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessibleRegisterBin(id: ownerID)
        return RegisterEntity(register: moved, registerBin: board)
    }
}
