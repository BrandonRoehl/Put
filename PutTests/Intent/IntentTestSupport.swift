import Foundation
@testable import Put

/// Test lock policy behind the shared accessible-Putboard seam. Production uses
/// `UnrestrictedPutboardAccess` until the locked-Putboard feature lands.
final class FakePutboardAccess: PutboardAccessProviding {
    var lockedBoardIDs: Set<UUID> = []

    func accessiblePutboards(in store: any PutStore) throws -> [PutboardSnapshot] {
        try store.putboards().filter { !lockedBoardIDs.contains($0.id) }
    }

    func isPutboardAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        guard !lockedBoardIDs.contains(id) else { return false }
        return try store.putboard(id: id) != nil
    }
}

enum IntentFixtures {
    static let baseTime = Date(timeIntervalSince1970: 1_800_000_000)

    static func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.savePutboard(.clipboardHistory(updatedAt: baseTime))
        return store
    }

    @discardableResult
    static func saveRegister(
        in store: any PutStore,
        id: UUID = UUID(),
        on boardID: UUID,
        kind: RegisterKind = .text,
        text: String? = nil,
        sourceAppName: String? = nil,
        snapshotPayload: Data? = nil,
        localPayload: Data? = nil,
        isSyncEligible: Bool = true,
        captureTime: Date? = nil,
        entryTime: Date?,
        updatedAt: Date? = nil
    ) throws -> RegisterSnapshot {
        let snapshot = RegisterSnapshot(
            id: id,
            putboardID: boardID,
            kind: kind,
            text: text,
            sourceAppName: sourceAppName,
            snapshotPayload: snapshotPayload,
            localPayload: localPayload,
            isSyncEligible: isSyncEligible,
            captureTime: captureTime ?? entryTime,
            entryTime: entryTime,
            updatedAt: updatedAt ?? entryTime
        )
        try store.saveRegister(snapshot)
        return snapshot
    }
}
