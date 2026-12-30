import AppIntents
import Foundation

/// Creates a new plain-text Register in a chosen Putboard or Clipboard History.
nonisolated struct CreateTextRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Text Register"
    static let description = IntentDescription(
        "Creates a plain-text Register in a chosen Putboard or Clipboard History.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "create", "text", "clipboard"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$putboard,
            .hasAnyValue,
            {
                Summary("Create Text Register from \(\.$text) in \(\.$putboard)")
            },
            otherwise: {
                Summary("Create Text Register from \(\.$text)")
            }
        )
    }

    @Parameter(title: "Text")
    var text: String

    @Parameter(title: "Putboard")
    var putboard: PutboardEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let text = text
        let putboard = putboard
        let entity = try await MainActor.run {
            try Self.resolve(
                text: text,
                putboard: putboard,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        text: String,
        putboard: PutboardEntity?,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let register = try service.createTextRegister(
            text: text,
            putboardID: putboard?.id
        )
        guard let ownerID = register.putboardID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessiblePutboard(id: ownerID)
        return RegisterEntity(register: register, putboard: board)
    }
}
