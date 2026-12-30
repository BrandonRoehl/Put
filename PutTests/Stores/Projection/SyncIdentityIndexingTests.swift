import Foundation
import Testing

@testable import Put

struct SyncIdentityIndexingTests {
    private let base = StorageFixtures.timestamp

    @Test func duplicateRemoteRegisterIdentityIsRejectedBeforeMutationOrUpload() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let original = try store.registers()
        let duplicateID = UUID()
        let register = ProjectedRegisterSnapshot(
            id: duplicateID,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: "first",
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        var second = register
        second.text = "different content with same identity"
        let remote = ProjectionSnapshot(
            registerBins: try store.registerBins(),
            registers: [register, second],
            historyCapacity: 100
        )
        let transport = SyncTestTransport(remoteSnapshot: remote)
        let controller = SyncProjectionController(store: store) { transport }

        await #expect(throws: ProjectionSyncError.duplicateRegisterIdentity(duplicateID)) {
            try await controller.setEnabled(true)
        }
        #expect(!controller.isEnabled)
        #expect(transport.stopCount == 1)
        #expect(transport.uploads.isEmpty)
        #expect(try store.registers() == original)
    }

    @Test func duplicateRemoteRegisterBinIdentityIsRejectedBeforeMutationOrUpload() async throws {
        let store = try StorageFixtures.makeStore()
        try StorageFixtures.seed(store)
        let original = try store.registers()
        let duplicateID = UUID()
        let board = RegisterBinSnapshot(
            id: duplicateID,
            name: "First",
            colorName: RegisterBinPalette.blue.rawValue,
            orderIndex: 1,
            updatedAt: base
        )
        var second = board
        second.name = "Second with same identity"
        let remote = ProjectionSnapshot(
            registerBins: [board, second],
            registers: [],
            historyCapacity: 100
        )
        let transport = SyncTestTransport(remoteSnapshot: remote)
        let controller = SyncProjectionController(store: store) { transport }

        await #expect(throws: ProjectionSyncError.duplicateRegisterBinIdentity(duplicateID)) {
            try await controller.setEnabled(true)
        }
        #expect(!controller.isEnabled)
        #expect(transport.stopCount == 1)
        #expect(transport.uploads.isEmpty)
        #expect(try store.registers() == original)
    }

    @Test func indexedMergePreservesLocalRemoteAndDeletionDecisions() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        let transport = SyncTestTransport()
        let controller = SyncProjectionController(store: store) { transport }
        let ids = (0..<6).map { _ in UUID() }
        let localNewerID = ids[0]
        let remoteNewerID = ids[1]
        let unchangedID = ids[2]
        let localDeletedID = ids[3]
        let remoteDeletedID = ids[4]
        let localNewID = ids[5]
        let remoteNewID = UUID()

        for id in ids {
            try store.saveRegister(
                RegisterSnapshot(
                    id: id,
                    registerBinID: RegisterBinIdentifiers.clipboardHistory,
                    kind: .text,
                    text: "baseline-\(id.uuidString)",
                    isSyncEligible: true,
                    captureTime: base,
                    entryTime: base,
                    updatedAt: base
                )
            )
        }
        try await controller.setEnabled(true)
        let baselineRemote = try #require(transport.uploads.last)
        let updates = [localNewerID, remoteNewerID, unchangedID, localDeletedID, remoteDeletedID]
        for id in updates {
            try store.saveRegister(
                RegisterSnapshot(
                    id: id,
                    registerBinID: RegisterBinIdentifiers.clipboardHistory,
                    kind: .text,
                    text: "baseline-\(id.uuidString)",
                    isSyncEligible: true,
                    captureTime: base,
                    entryTime: base,
                    updatedAt: localNewerID == id ? base.addingTimeInterval(20) : base
                )
            )
        }
        try store.deleteRegister(id: localDeletedID)
        try store.saveRegister(
            RegisterSnapshot(
                id: remoteDeletedID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "baseline-\(remoteDeletedID.uuidString)",
                isSyncEligible: true,
                captureTime: base,
                entryTime: base,
                updatedAt: base
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: localNewID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "local new",
                isSyncEligible: true,
                captureTime: base.addingTimeInterval(30),
                entryTime: base.addingTimeInterval(30),
                updatedAt: base.addingTimeInterval(30)
            )
        )

        var remote = baselineRemote
        remote.registers = remote.registers.map { register in
            var updated = register
            switch register.id {
            case remoteNewerID:
                updated.text = "remote newer"
                updated.updatedAt = base.addingTimeInterval(30)
            case remoteDeletedID:
                break
            default:
                break
            }
            return updated
        }
        remote.registers.removeAll { $0.id == remoteDeletedID }
        remote.registers.append(
            ProjectedRegisterSnapshot(
                id: remoteNewID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "remote new",
                captureTime: base.addingTimeInterval(40),
                entryTime: base.addingTimeInterval(40),
                updatedAt: base.addingTimeInterval(40)
            )
        )
        transport.remoteSnapshot = remote

        try await controller.refreshFromStore()

        #expect(try store.register(id: localNewerID)?.updatedAt == base.addingTimeInterval(20))
        #expect(try store.register(id: remoteNewerID)?.text == "remote newer")
        #expect(try store.register(id: unchangedID)?.updatedAt == base)
        #expect(try store.register(id: localDeletedID) == nil)
        #expect(try store.register(id: remoteDeletedID) == nil)
        #expect(try store.register(id: localNewID)?.text == "local new")
        #expect(try store.register(id: remoteNewID)?.text == "remote new")
        let uploadedIDs = Set(try #require(transport.uploads.last).registers.map(\.id))
        #expect(uploadedIDs.contains(localNewerID))
        #expect(uploadedIDs.contains(remoteNewerID))
        #expect(uploadedIDs.contains(unchangedID))
        #expect(!uploadedIDs.contains(localDeletedID))
        #expect(!uploadedIDs.contains(remoteDeletedID))
        #expect(uploadedIDs.contains(localNewID))
        #expect(uploadedIDs.contains(remoteNewID))
    }
}
