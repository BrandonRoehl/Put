import AppIntents
import Foundation

/// Opens the Putboard overlay through the app delegate's existing presentation path.
nonisolated struct OpenPutIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Put"
    static let description = IntentDescription(
        "Opens the Putboard overlay.",
        categoryName: "Putboards",
        searchKeywords: ["Put", "Putboard", "clipboard", "overlay"]
    )
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        try await MainActor.run {
            try Self.run(services: PutAppServices.shared)
        }
        return .result()
    }

    /// Testable intent body; prepares shared services before presenting Put.
    @MainActor
    static func run(services: PutAppServices) throws {
        try services.prepare()
        services.openPut()
    }
}
