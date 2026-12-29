import Foundation
import SwiftData

enum PutStoreError: Error, Equatable {
    case invalidHistoryCapacity(Int)
}

/// Canonical local store seam. Capture and UI code write here, never to the projection.
@MainActor
protocol PutStore: AnyObject {
    func savePutboard(_ board: PutboardSnapshot) throws
    func deletePutboard(id: UUID) throws
    func putboard(id: UUID) throws -> PutboardSnapshot?
    func putboards() throws -> [PutboardSnapshot]

    func saveRegister(_ register: RegisterSnapshot) throws
    func deleteRegister(id: UUID) throws
    func register(id: UUID) throws -> RegisterSnapshot?
    func registers() throws -> [RegisterSnapshot]

    func setSetting(_ value: String, forKey key: String) throws
    func setting(forKey key: String) throws -> String?
    func setHistoryCapacity(_ count: Int) throws
    func historyCapacity() throws -> Int

    /// Only sync-eligible records and history capacity enter this snapshot.
    func projectionSnapshot() throws -> ProjectionSnapshot

    /// Idempotent remote application by stable ID, without capture rules or content dedupe.
    func applyRemotePutboard(_ board: PutboardSnapshot) throws
    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws
    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws
    func applyRemote(_ snapshot: ProjectionSnapshot) throws
}

/// Store configurations. The canonical store always disables CloudKit.
enum PutStoreConfiguration {
    static let cloudKitContainerIdentifier = "iCloud.com.brandonroehl.Put"

    static func canonical(url: URL? = nil, inMemory: Bool = false) -> ModelConfiguration {
        if let url {
            return ModelConfiguration(
                "PutLocal",
                schema: CanonicalSchema.schema,
                url: url,
                cloudKitDatabase: .none
            )
        }
        return ModelConfiguration(
            "PutLocal",
            schema: CanonicalSchema.schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
    }

    static func projection(
        url: URL? = nil,
        inMemory: Bool = false,
        cloudKitEnabled: Bool = true
    ) -> ModelConfiguration {
        let usesCloudKit = cloudKitEnabled && !inMemory
        let database: ModelConfiguration.CloudKitDatabase = usesCloudKit ? .automatic : .none
        if let url {
            return ModelConfiguration(
                "PutProjection",
                schema: ProjectionSchema.schema,
                url: url,
                cloudKitDatabase: database
            )
        }
        return ModelConfiguration(
            "PutProjection",
            schema: ProjectionSchema.schema,
            isStoredInMemoryOnly: inMemory || !cloudKitEnabled,
            cloudKitDatabase: database
        )
    }
}
