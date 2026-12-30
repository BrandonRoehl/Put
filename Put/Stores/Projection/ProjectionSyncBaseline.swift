import Foundation

/// Device-local bookkeeping of the last successfully projected canonical snapshot.
/// Used to distinguish local deletions from remote ones without syncing this metadata.
nonisolated struct ProjectionSyncBaseline: Codable, Equatable, Sendable {
    nonisolated struct Entry: Codable, Equatable, Sendable {
        var id: UUID
        var updatedAt: Date?
    }

    var registerBins: [Entry]
    var registers: [Entry]

    init(registerBins: [Entry] = [], registers: [Entry] = []) {
        self.registerBins = registerBins
        self.registers = registers
    }

    init(snapshot: ProjectionSnapshot) {
        self.registerBins = snapshot.registerBins.map {
            Entry(id: $0.id, updatedAt: $0.updatedAt)
        }
        self.registers = snapshot.registers.map {
            Entry(id: $0.id, updatedAt: $0.updatedAt)
        }
    }

    func registerBinEntry(_ id: UUID) -> Entry? {
        registerBins.first { $0.id == id }
    }

    func registerEntry(_ id: UUID) -> Entry? {
        registers.first { $0.id == id }
    }
}

extension PutStore {
    func projectionBaseline() throws -> ProjectionSyncBaseline? {
        guard let raw = try setting(forKey: SyncSettingKeys.projectionBaseline),
            let data = raw.data(using: .utf8)
        else {
            return nil
        }
        return try? JSONDecoder().decode(ProjectionSyncBaseline.self, from: data)
    }

    func setProjectionBaseline(_ baseline: ProjectionSyncBaseline) throws {
        let data = try JSONEncoder().encode(baseline)
        try setSetting(
            String(decoding: data, as: UTF8.self),
            forKey: SyncSettingKeys.projectionBaseline
        )
    }
}
