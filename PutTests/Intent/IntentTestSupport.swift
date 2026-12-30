import Foundation
@testable import Put

/// Test lock policy behind the shared accessible-RegisterBin seam. Production uses
/// `UnrestrictedRegisterBinAccess` until the locked-RegisterBin feature lands.
final class FakeRegisterBinAccess: RegisterBinAccessProviding {
    var lockedBoardIDs: Set<UUID> = []

    func accessibleRegisterBins(in store: any PutStore) throws -> [RegisterBinSnapshot] {
        try store.registerBins().filter { !lockedBoardIDs.contains($0.id) }
    }

    func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws -> Bool {
        guard !lockedBoardIDs.contains(id) else { return false }
        return try store.registerBin(id: id) != nil
    }
}

enum IntentFixtures {
    static let baseTime = Date(timeIntervalSince1970: 1_800_000_000)

    static func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: baseTime))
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
            registerBinID: boardID,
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
