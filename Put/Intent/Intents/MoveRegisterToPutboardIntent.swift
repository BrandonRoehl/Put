import AppIntents
import Foundation

/// Moves an existing accessible Register to an accessible Putboard and returns
/// the updated Register entity. Locked Putboards are rejected as targets.
nonisolated struct MoveRegisterToPutboardIntent: AppIntent {
    static let title: LocalizedStringResource = "Move Register to Putboard"
    static let description = IntentDescription(
        "Moves a Register to a Putboard in Put.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "Putboard", "move"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        Summary("Move \(\.$register) to \(\.$putboard)")
    }

    @Parameter(title: "Register")
    var register: RegisterEntity

    @Parameter(title: "Putboard")
    var putboard: PutboardEntity

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let register = register
        let putboard = putboard
        let entity = try await MainActor.run {
            try Self.resolve(
                register: register,
                putboard: putboard,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        register: RegisterEntity,
        putboard: PutboardEntity,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let moved = try service.moveRegister(
            id: register.id,
            toPutboard: putboard.id,
            at: services.now()
        )
        guard let ownerID = moved.putboardID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessiblePutboard(id: ownerID)
        return RegisterEntity(register: moved, putboard: board)
    }
}
