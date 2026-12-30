import AppIntents
import Foundation

/// Creates a new plain-text Register in a chosen RegisterBin or Clipboard History.
nonisolated struct CreateTextRegisterIntent: AppIntent {
    static let title: LocalizedStringResource = "Create Text Register"
    static let description = IntentDescription(
        "Creates a plain-text Register in a chosen Bin or Clipboard History.",
        categoryName: "Registers",
        searchKeywords: ["Put", "Register", "create", "text", "clipboard"],
        resultValueName: "Register"
    )

    static var parameterSummary: some ParameterSummary {
        When(
            \.$registerBin,
            .hasAnyValue,
            {
                Summary("Create Text Register from \(\.$text) in \(\.$registerBin)")
            },
            otherwise: {
                Summary("Create Text Register from \(\.$text)")
            }
        )
    }

    @Parameter(title: "Text")
    var text: String

    @Parameter(title: "Bin")
    var registerBin: RegisterBinEntity?

    func perform() async throws -> some IntentResult & ReturnsValue<RegisterEntity> {
        let text = text
        let registerBin = registerBin
        let entity = try await MainActor.run {
            try Self.resolve(
                text: text,
                registerBin: registerBin,
                services: PutAppServices.shared
            )
        }
        return .result(value: entity)
    }

    /// Testable intent body over the shared app-services seam.
    @MainActor
    static func resolve(
        text: String,
        registerBin: RegisterBinEntity?,
        services: PutAppServices
    ) throws -> RegisterEntity {
        let service = try services.preparedIntentService()
        let register = try service.createTextRegister(
            text: text,
            registerBinID: registerBin?.id
        )
        guard let ownerID = register.registerBinID else {
            throw PutIntentError.storageFailure
        }
        let board = try service.accessibleRegisterBin(id: ownerID)
        return RegisterEntity(register: register, registerBin: board)
    }
}
