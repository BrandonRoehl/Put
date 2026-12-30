import AppIntents
import Foundation

/// Creates a new link Register from an absolute URL in a chosen RegisterBin or Clipboard History.
nonisolated struct CreateLinkRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Link Register"
    static let description = IntentDescription(
        "Creates a link Register from an absolute URL in a Bin or Clipboard History.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "create", "link", "URL", "clipboard"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$registerBin,
            .hasAnyValue,
            {
                Summary("Create Link Register from \(\.$url) in \(\.$registerBin)")
            },
            otherwise: {
                Summary("Create Link Register from \(\.$url)")
            }
        )
    }

    @Parameter(title: "URL")
    var url: URL

    @Parameter(title: "Bin")
    var registerBin: RegisterBinEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let url = url
        let registerBin = registerBin
        let entity = try await MainActor.run {
            try Self.resolve(
                url: url,
                registerBin: registerBin,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        url: URL,
        registerBin: RegisterBinEntity?,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let register = try service.createLinkRegister(
            url: url,
            registerBinID: registerBin?.id
        )
        guard let ownerID = register.registerBinID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessibleRegisterBin(id: ownerID)
        return RegisterEntity(register: register, registerBin: board)
    }
}
