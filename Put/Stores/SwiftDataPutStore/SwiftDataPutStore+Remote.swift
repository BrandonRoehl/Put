import Foundation
import SwiftData

extension SwiftDataPutStore {
    func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
        do {
            try stageRemoteRegisterBin(board)
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
    }

    func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        do {
            try stageRemoteRegister(register)
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
    }

    func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
        try validateHistoryCapacity(count)
        let evictedIDs: [UUID]
        do {
            try stageHistoryCapacity(count, updatedAt: updatedAt)
            evictedIDs = try evictOverflowingHistory(at: updatedAt ?? Date(), capacity: count)
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
    }

    func applyRemote(_ snapshot: ProjectionSnapshot) throws {
        try validateHistoryCapacity(snapshot.historyCapacity)
        let evictedIDs: [UUID]
        do {
            for board in snapshot.registerBins {
                try stageRemoteRegisterBin(board)
            }
            for register in snapshot.registers {
                try stageRemoteRegister(register)
            }
            try stageHistoryCapacity(
                snapshot.historyCapacity,
                updatedAt: snapshot.historyCapacityUpdatedAt
            )
            evictedIDs = try evictOverflowingHistory(
                at: snapshot.historyCapacityUpdatedAt ?? Date(),
                capacity: snapshot.historyCapacity
            )
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
    }
}

private extension SwiftDataPutStore {
    func validateHistoryCapacity(_ count: Int) throws {
        guard HistoryCapacity.allowedCounts.contains(count) else {
            throw PutStoreError.invalidHistoryCapacity(count)
        }
    }

    func stageRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
        if let model = try fetchRegisterBin(id: board.id) {
            apply(board, to: model)
        } else {
            let model = RegisterBin(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
    }

    func stageRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        let ownerID = try validatedOwnerID(register.registerBinID)
        let target: Register
        if let existing = try fetchRegister(id: register.id) {
            guard RegisterSnapshot(model: existing).isProjectionEligible else { return }
            target = existing
        } else {
            target = Register(id: register.id)
            context.insert(target)
        }
        target.registerBinID = ownerID
        target.kindRawValue = register.kind.rawValue
        target.text = register.text
        // Synced payloads are remote-authoritative; Source app and local payloads stay local.
        target.snapshotPayload = register.payloadData
        target.isSyncEligible = true
        target.captureTime = register.captureTime
        target.entryTime = register.entryTime
        target.updatedAt = register.updatedAt
        target.searchableText = RegisterSnapshot(model: target).searchableText
    }
}
