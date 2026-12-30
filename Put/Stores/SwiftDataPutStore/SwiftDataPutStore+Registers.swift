import Foundation
import SwiftData

extension SwiftDataPutStore {
    func saveRegister(_ register: RegisterSnapshot) throws {
        var normalized = register
        let ownerID = try validatedOwnerID(register.putboardID)
        normalized.putboardID = ownerID
        let evictedIDs: [UUID]
        do {
            let target: Register
            if let model = try fetchRegister(id: normalized.id) {
                target = model
            } else {
                target = Register(id: normalized.id)
                context.insert(target)
            }
            apply(normalized, to: target)
            evictedIDs = try evictOverflowingHistory(at: Date())
        } catch {
            context.rollback()
            throw error
        }
        try saveOrRollback()
        cleanupImageExports(for: evictedIDs)
    }

    /// Normalizes a nil owner to Clipboard History only when that Putboard exists.
    func validatedOwnerID(_ ownerID: UUID?) throws -> UUID {
        guard let ownerID else {
            let historyID = PutboardIdentifiers.clipboardHistory
            try requirePutboardExists(historyID)
            return historyID
        }
        try requirePutboardExists(ownerID)
        return ownerID
    }

    func requirePutboardExists(_ id: UUID) throws {
        guard try fetchPutboard(id: id) != nil else {
            throw PutStoreError.putboardNotFound(id)
        }
    }
}
