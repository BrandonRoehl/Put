import Foundation
import SwiftData

extension SwiftDataPutStore {
    func saveRegister(_ register: RegisterSnapshot) throws {
        var normalized = register
        let ownerID = try validatedOwnerID(register.registerBinID)
        normalized.registerBinID = ownerID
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

    /// Normalizes a nil owner to Clipboard History only when that RegisterBin exists.
    func validatedOwnerID(_ ownerID: UUID?) throws -> UUID {
        guard let ownerID else {
            let historyID = RegisterBinIdentifiers.clipboardHistory
            try requireRegisterBinExists(historyID)
            return historyID
        }
        try requireRegisterBinExists(ownerID)
        return ownerID
    }

    func requireRegisterBinExists(_ id: UUID) throws {
        guard try fetchRegisterBin(id: id) != nil else {
            throw PutStoreError.registerBinNotFound(id)
        }
    }
}
