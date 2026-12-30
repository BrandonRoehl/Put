import AppIntents
import Foundation

/// Stable App Entity representation of a Putboard. Locked Putboards never come
/// from the shared accessible-Putboard seam, so they cannot be selected here.
nonisolated struct PutboardEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Putboard")
    static let defaultQuery = PutboardEntityQuery()

    let id: UUID

    @Property(title: "Name")
    var name: String

    @Property(title: "Color")
    var colorName: String

    @Property(title: "Clipboard History")
    var isClipboardHistory: Bool

    init(snapshot: PutboardSnapshot) {
        self.id = snapshot.id
        self.name = snapshot.name
        self.colorName = snapshot.color.rawValue
        self.isClipboardHistory = snapshot.isClipboardHistory
    }

    var colorDisplayName: String {
        PutboardPalette(rawValue: colorName)?.displayName ?? "Gray"
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: isClipboardHistory
                ? "Built-in Putboard"
                : "\(colorDisplayName) Putboard",
            image: .init(
                systemName: isClipboardHistory ? "clock.arrow.circlepath" : "clipboard.fill"
            )
        )
    }
}

/// Resolves and lists accessible Putboards in Putboard order. Id resolution keeps
/// Putboard order; string matching is case- and diacritic-insensitive substring.
nonisolated struct PutboardEntityQuery: EntityStringQuery {
    private let services: PutAppServices?

    nonisolated init() {
        services = nil
    }

    nonisolated init(services: PutAppServices) {
        self.services = services
    }

    func entities(for identifiers: [UUID]) async throws -> [PutboardEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            let identifiers = Set(identifiers)
            return try service.accessiblePutboards()
                .filter { identifiers.contains($0.id) }
                .map(PutboardEntity.init(snapshot:))
        }
    }

    func entities(matching string: String) async throws -> [PutboardEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return try service.accessiblePutboards()
                .filter { query.isEmpty || $0.name.localizedStandardContains(query) }
                .map(PutboardEntity.init(snapshot:))
        }
    }

    func suggestedEntities() async throws -> [PutboardEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            return try service.accessiblePutboards().map(PutboardEntity.init(snapshot:))
        }
    }

    @MainActor
    private static func preparedService(_ services: PutAppServices?) throws -> PutIntentService {
        let resolved = services ?? PutAppServices.shared
        try resolved.prepare()
        return resolved.intentService
    }
}
