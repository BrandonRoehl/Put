import Foundation
import SwiftData

extension SwiftDataPutStore {
    func applyRemotePutboard(_ board: PutboardSnapshot) throws {
        do {
            try stageRemotePutboard(board)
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
            for board in snapshot.putboards {
                try stageRemotePutboard(board)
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

    func stageRemotePutboard(_ board: PutboardSnapshot) throws {
        if let model = try fetchPutboard(id: board.id) {
            apply(board, to: model)
        } else {
            let model = Putboard(id: board.id)
            apply(board, to: model)
            context.insert(model)
        }
    }

    func stageRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
        let ownerID = try validatedOwnerID(register.putboardID)
        let target: Register
        if let existing = try fetchRegister(id: register.id) {
            guard RegisterSnapshot(model: existing).isProjectionEligible else { return }
            target = existing
        } else {
            target = Register(id: register.id)
            context.insert(target)
        }
        target.putboardID = ownerID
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
