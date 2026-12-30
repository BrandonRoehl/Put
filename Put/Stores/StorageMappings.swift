import Foundation

nonisolated enum StorageSnapshotSorting {
    static func boards(_ lhs: RegisterBinSnapshot, _ rhs: RegisterBinSnapshot) -> Bool {
        if lhs.isClipboardHistory != rhs.isClipboardHistory { return lhs.isClipboardHistory }
        if lhs.orderIndex != rhs.orderIndex { return lhs.orderIndex < rhs.orderIndex }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    static func registers(_ lhs: RegisterSnapshot, _ rhs: RegisterSnapshot) -> Bool {
        registerEntryOrder(
            lhsEntry: lhs.entryTime,
            lhsID: lhs.id,
            rhsEntry: rhs.entryTime,
            rhsID: rhs.id
        )
    }

    /// RegisterBin order for Register identities: newest entry first, then stable UUID order.
    static func registerEntryOrder(
        lhsEntry: Date?,
        lhsID: UUID,
        rhsEntry: Date?,
        rhsID: UUID
    ) -> Bool {
        let lhsDate = lhsEntry ?? .distantPast
        let rhsDate = rhsEntry ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        return lhsID.uuidString < rhsID.uuidString
    }

    /// Cross-RegisterBin Search order: newest entry first, then RegisterBin order,
    /// then stable UUID order as the deterministic tie-breaker.
    static func multiRegisterBinRegisterOrder(
        lhsEntry: Date?,
        lhsRegisterBinIndex: Int,
        lhsID: UUID,
        rhsEntry: Date?,
        rhsRegisterBinIndex: Int,
        rhsID: UUID
    ) -> Bool {
        let lhsDate = lhsEntry ?? .distantPast
        let rhsDate = rhsEntry ?? .distantPast
        if lhsDate != rhsDate { return lhsDate > rhsDate }
        if lhsRegisterBinIndex != rhsRegisterBinIndex {
            return lhsRegisterBinIndex < rhsRegisterBinIndex
        }
        return lhsID.uuidString < rhsID.uuidString
    }

    static func projectedRegisters(
        _ lhs: ProjectedRegisterSnapshot,
        _ rhs: ProjectedRegisterSnapshot
    ) -> Bool {
        let lhsEntry = lhs.entryTime ?? .distantPast
        let rhsEntry = rhs.entryTime ?? .distantPast
        if lhsEntry != rhsEntry { return lhsEntry > rhsEntry }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

nonisolated extension RegisterBinSnapshot {
    init(model: RegisterBin) {
        self.init(
            id: model.id,
            isClipboardHistory: model.isClipboardHistory,
            name: model.name,
            colorName: model.colorName,
            orderIndex: model.orderIndex,
            updatedAt: model.updatedAt
        )
    }
}

nonisolated extension RegisterSnapshot {
    init(model: Register) {
        self.init(
            id: model.id,
            registerBinID: model.registerBinID,
            kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
            text: model.text,
            sourceAppBundleID: model.sourceAppBundleID,
            sourceAppName: model.sourceAppName,
            snapshotPayload: model.snapshotPayload,
            localPayload: model.localPayload,
            localMetadataPayload: model.localMetadataPayload,
            isSyncEligible: model.isSyncEligible,
            captureTime: model.captureTime,
            entryTime: model.entryTime,
            updatedAt: model.updatedAt
        )
    }
}

nonisolated extension ProjectedRegisterSnapshot {
    init(canonical register: RegisterSnapshot) {
        self.init(
            id: register.id,
            registerBinID: register.registerBinID,
            kind: register.kind,
            text: register.text,
            payloadData: register.syncSafeSnapshotPayload,
            captureTime: register.captureTime,
            entryTime: register.entryTime,
            updatedAt: register.updatedAt
        )
    }
}
