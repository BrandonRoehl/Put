import AppIntents
import Foundation

/// Stable App Entity representation of a Register. Exposes readable metadata and
/// never binary image/file payloads. Locked Putboard Registers never resolve.
nonisolated struct RegisterEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Register")
    static let defaultQuery = RegisterEntityQuery()

    let id: UUID

    @Property(title: "Kind")
    var kind: RegisterKindOption

    @Property(title: "Summary")
    var summary: String

    @Property(title: "Source App")
    var sourceAppName: String?

    @Property(title: "Putboard")
    var putboardName: String

    @Property(title: "Captured")
    var captureTime: Date?

    @Property(title: "Entered")
    var entryTime: Date?

    init(register: RegisterSnapshot, putboard: PutboardSnapshot) {
        self.id = register.id
        self.kind = RegisterKindOption(kind: register.kind)
        self.summary = Self.summaryText(for: register)
        self.sourceAppName = register.sourceAppName
        self.putboardName = putboard.name
        self.captureTime = register.captureTime
        self.entryTime = register.entryTime
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(kind.displayName) · \(Self.displaySnippet(summary))",
            subtitle: "\(putboardName)",
            image: .init(systemName: kind.symbolName)
        )
    }

    static func summaryText(for register: RegisterSnapshot) -> String {
        let raw: String
        if let text = register.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            raw = text
        } else if let projected = register.capturedSnapshot?.plainTextProjection,
            !projected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            raw = projected
        } else if !register.fileDisplayNames.isEmpty {
            raw = register.fileDisplayNames.joined(separator: ", ")
        } else {
            switch register.kind {
            case .text: raw = "Text"
            case .richText: raw = "Rich Text"
            case .link: raw = "Link"
            case .image: raw = "Image"
            case .files: raw = "Files"
            }
        }
        let collapsed = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let trimmed = collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > 160 else { return trimmed }
        return String(trimmed.prefix(160)) + "…"
    }

    private static let displaySnippetLimit = 80

    private static func displaySnippet(_ summary: String) -> String {
        guard summary.count > displaySnippetLimit else { return summary }
        return String(summary.prefix(displaySnippetLimit)) + "…"
    }
}

/// Resolves accessible Registers by ID and searches accessible Registers with the
/// existing case- and diacritic-insensitive substring semantics.
nonisolated struct RegisterEntityQuery: EntityStringQuery {
    static let suggestedLimit = 20

    private let services: PutAppServices?

    nonisolated init() {
        services = nil
    }

    nonisolated init(services: PutAppServices) {
        self.services = services
    }

    func entities(for identifiers: [UUID]) async throws -> [RegisterEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            let boards = try service.accessiblePutboards()
            let boardsByID = Dictionary(uniqueKeysWithValues: boards.map { ($0.id, $0) })
            var seen = Set<UUID>()
            var entities: [RegisterEntity] = []
            for id in identifiers where seen.insert(id).inserted {
                guard let register = try service.accessibleRegister(id: id),
                    let ownerID = register.putboardID,
                    let board = boardsByID[ownerID]
                else {
                    continue
                }
                entities.append(RegisterEntity(register: register, putboard: board))
            }
            return entities
        }
    }

    func entities(matching string: String) async throws -> [RegisterEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            return try Self.entities(
                for: service.matchingRegisters(matching: string),
                service: service,
                limit: nil
            )
        }
    }

    func suggestedEntities() async throws -> [RegisterEntity] {
        let injected = services
        return try await MainActor.run {
            let service = try Self.preparedService(injected)
            return try Self.entities(
                for: service.matchingRegisters(matching: ""),
                service: service,
                limit: Self.suggestedLimit
            )
        }
    }

    @MainActor
    private static func entities(
        for registers: [RegisterSnapshot],
        service: PutIntentService,
        limit: Int?
    ) throws -> [RegisterEntity] {
        let boardsByID = Dictionary(
            uniqueKeysWithValues: try service.accessiblePutboards().map { ($0.id, $0) }
        )
        let bounded = limit.map { Array(registers.prefix($0)) } ?? registers
        return bounded.compactMap { register in
            guard let ownerID = register.putboardID, let board = boardsByID[ownerID] else {
                return nil
            }
            return RegisterEntity(register: register, putboard: board)
        }
    }

    @MainActor
    private static func preparedService(_ services: PutAppServices?) throws -> PutIntentService {
        let resolved = services ?? PutAppServices.shared
        try resolved.prepare()
        return resolved.intentService
    }
}
