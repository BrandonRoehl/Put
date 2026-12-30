import AppIntents
import Foundation

/// Stable App Entity representation of a RegisterBin. Locked RegisterBins never come
/// from the shared accessible-RegisterBin seam, so they cannot be selected here.
nonisolated struct RegisterBinEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Bin")
    static let defaultQuery = RegisterBinEntityQuery()

    let id: UUID

    @Property(title: "Name")
    var name: String

    @Property(title: "Color")
    var colorName: String

    @Property(title: "Clipboard History")
    var isClipboardHistory: Bool

    init(snapshot: RegisterBinSnapshot) {
        self.id = snapshot.id
        self.name = snapshot.name
        self.colorName = snapshot.color.rawValue
        self.isClipboardHistory = snapshot.isClipboardHistory
    }

    var colorDisplayName: String {
        RegisterBinPalette(rawValue: colorName)?.displayName ?? "Gray"
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: isClipboardHistory
                ? "Built-in Bin"
                : "\(colorDisplayName) Bin",
            image: .init(
                systemName: isClipboardHistory ? "clock.arrow.circlepath" : "clipboard.fill"
            )
        )
    }
}

/// Resolves and lists accessible RegisterBins in RegisterBin order. Id resolution keeps
/// RegisterBin order; string matching is case- and diacritic-insensitive substring.
nonisolated struct RegisterBinEntityQuery: EntityStringQuery {
    private let services: PutAppServices?

    nonisolated init() {
        services = nil
    }

    nonisolated init(services: PutAppServices) {
        self.services = services
    }

    func entities(for identifiers: [UUID]) async throws -> [RegisterBinEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            let identifiers = Set(identifiers)
            return try service.accessibleRegisterBins()
                .filter { identifiers.contains($0.id) }
                .map(RegisterBinEntity.init(snapshot:))
        }
    }

    func entities(matching string: String) async throws -> [RegisterBinEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return try service.accessibleRegisterBins()
                .filter { query.isEmpty || $0.name.localizedStandardContains(query) }
                .map(RegisterBinEntity.init(snapshot:))
        }
    }

    func suggestedEntities() async throws -> [RegisterBinEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            return try service.accessibleRegisterBins().map(RegisterBinEntity.init(snapshot:))
        }
    }

    @MainActor
    private static func preparedService(_ services: PutAppServices?) throws -> PutIntentService {
        let resolved = services ?? PutAppServices.shared
        try resolved.prepare()
        return resolved.intentService
    }
}
