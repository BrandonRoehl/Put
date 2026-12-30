import Foundation
import SwiftData

/// SwiftData-backed projection store. Production opens it with CloudKit `.automatic`.
final class SwiftDataProjectionTransport: ProjectionTransport {
    private var container: ModelContainer?
    private var context: ModelContext?

    init(container: ModelContainer) {
        self.container = container
        self.context = ModelContext(container)
    }

    convenience init(configuration: ModelConfiguration) throws {
        let container = try ModelContainer(
            for: ProjectionSchema.schema,
            configurations: [configuration]
        )
        self.init(container: container)
    }

    func upload(_ snapshot: ProjectionSnapshot) throws {
        let context = try requireContext()
        try upsertBoards(snapshot.registerBins, using: context)
        try upsertRegisters(snapshot.registers, using: context)
        try upsertHistoryCapacity(
            snapshot.historyCapacity,
            updatedAt: snapshot.historyCapacityUpdatedAt,
            using: context
        )
        try context.save()
    }

    func currentSnapshot() throws -> ProjectionSnapshot {
        let context = try requireContext()
        let boards = try context.fetch(FetchDescriptor<ProjectedRegisterBin>())
            .map { RegisterBinSnapshot(projected: $0) }
            .sorted { StorageSnapshotSorting.boards($0, $1) }
        let registers = try context.fetch(FetchDescriptor<ProjectedRegister>())
            .map { ProjectedRegisterSnapshot(projected: $0) }
            .sorted { StorageSnapshotSorting.projectedRegisters($0, $1) }
        let capacity = try context.fetch(FetchDescriptor<ProjectedHistoryCapacity>())
            .first { $0.id == HistoryCapacity.projectedRecordID }
        return ProjectionSnapshot(
            registerBins: boards,
            registers: registers,
            historyCapacity: capacity?.capacity ?? HistoryCapacity.defaultCount,
            historyCapacityUpdatedAt: capacity?.updatedAt
        )
    }

    func stop() {
        context = nil
        container = nil
    }
}

private extension SwiftDataProjectionTransport {
    func requireContext() throws -> ModelContext {
        guard let context else { throw ProjectionTransportError.stopped }
        return context
    }

    func upsertBoards(_ boards: [RegisterBinSnapshot], using context: ModelContext) throws {
        let existing = try context.fetch(FetchDescriptor<ProjectedRegisterBin>())
        var byID: [UUID: ProjectedRegisterBin] = [:]
        for model in existing {
            if byID[model.id] == nil {
                byID[model.id] = model
            } else {
                context.delete(model)
            }
        }
        let incomingIDs = Set(boards.map(\.id))
        for id in byID.keys where !incomingIDs.contains(id) {
            if let model = byID.removeValue(forKey: id) {
                context.delete(model)
            }
        }
        for board in boards {
            let model: ProjectedRegisterBin
            if let found = byID[board.id] {
                model = found
            } else {
                model = ProjectedRegisterBin(id: board.id)
                context.insert(model)
                byID[board.id] = model
            }
            model.isClipboardHistory = board.isClipboardHistory
            model.name = board.name
            model.colorName = board.colorName
            model.orderIndex = board.orderIndex
            model.updatedAt = board.updatedAt
        }
    }

    func upsertRegisters(
        _ registers: [ProjectedRegisterSnapshot],
        using context: ModelContext
    ) throws {
        let existing = try context.fetch(FetchDescriptor<ProjectedRegister>())
        var byID: [UUID: ProjectedRegister] = [:]
        for model in existing {
            if byID[model.id] == nil {
                byID[model.id] = model
            } else {
                context.delete(model)
            }
        }
        let incomingIDs = Set(registers.map(\.id))
        for id in byID.keys where !incomingIDs.contains(id) {
            if let model = byID.removeValue(forKey: id) {
                context.delete(model)
            }
        }
        for register in registers {
            let model: ProjectedRegister
            if let found = byID[register.id] {
                model = found
            } else {
                model = ProjectedRegister(id: register.id)
                context.insert(model)
                byID[register.id] = model
            }
            model.registerBinID = register.registerBinID
            model.kindRawValue = register.kind.rawValue
            model.text = register.text
            model.payloadData = register.payloadData
            model.captureTime = register.captureTime
            model.entryTime = register.entryTime
            model.updatedAt = register.updatedAt
        }
    }

    func upsertHistoryCapacity(
        _ capacity: Int,
        updatedAt: Date?,
        using context: ModelContext
    ) throws {
        let existing = try context.fetch(FetchDescriptor<ProjectedHistoryCapacity>())
        let model: ProjectedHistoryCapacity
        if let found = existing.first(where: { $0.id == HistoryCapacity.projectedRecordID }) {
            model = found
            for duplicate in existing where duplicate !== found {
                context.delete(duplicate)
            }
        } else {
            for duplicate in existing {
                context.delete(duplicate)
            }
            model = ProjectedHistoryCapacity()
            context.insert(model)
        }
        model.capacity = capacity
        model.updatedAt = updatedAt
    }

}

private extension RegisterBinSnapshot {
    init(projected model: ProjectedRegisterBin) {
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

private extension ProjectedRegisterSnapshot {
    init(projected model: ProjectedRegister) {
        self.init(
            id: model.id,
            registerBinID: model.registerBinID,
            kind: RegisterKind(rawValue: model.kindRawValue) ?? .text,
            text: model.text,
            payloadData: model.payloadData,
            captureTime: model.captureTime,
            entryTime: model.entryTime,
            updatedAt: model.updatedAt
        )
    }
}
