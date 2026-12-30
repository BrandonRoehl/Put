import AppIntents
import Foundation

/// Creates a new link Register from an absolute URL in a chosen Putboard or Clipboard History.
nonisolated struct CreateLinkRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Link Register"
    static let description = IntentDescription(
        "Creates a link Register from an absolute URL in a Putboard or Clipboard History.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "create", "link", "URL", "clipboard"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$putboard,
            .hasAnyValue,
            {
                Summary("Create Link Register from \(\.$url) in \(\.$putboard)")
            },
            otherwise: {
                Summary("Create Link Register from \(\.$url)")
            }
        )
    }

    @Parameter(title: "URL")
    var url: URL

    @Parameter(title: "Putboard")
    var putboard: PutboardEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let url = url
        let putboard = putboard
        let entity = try await MainActor.run {
            try Self.resolve(
                url: url,
                putboard: putboard,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        url: URL,
        putboard: PutboardEntity?,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let register = try service.createLinkRegister(
            url: url,
            putboardID: putboard?.id
        )
        guard let ownerID = register.putboardID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessiblePutboard(id: ownerID)
        return RegisterEntity(register: register, putboard: board)
    }
}
