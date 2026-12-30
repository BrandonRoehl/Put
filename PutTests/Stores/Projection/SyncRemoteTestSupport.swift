import Foundation
import SwiftData

@testable import Put

enum RemoteSaveError: Error, Equatable {
    case failed
}

enum SyncRemoteFixtures {
    static let base = StorageFixtures.timestamp

    static func board(
        id: UUID = UUID(),
        name: String = "Remote",
        at date: Date = base
    ) -> RegisterBinSnapshot {
        RegisterBinSnapshot(
            id: id,
            name: name,
            colorName: RegisterBinPalette.green.rawValue,
            orderIndex: 1,
            updatedAt: date
        )
    }

    static func register(
        id: UUID = UUID(),
        owner: UUID?,
        text: String = "remote",
        at date: Date = base
    ) -> ProjectedRegisterSnapshot {
        ProjectedRegisterSnapshot(
            id: id,
            registerBinID: owner,
            kind: .text,
            text: text,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    static func historyRegister(
        id: UUID = UUID(),
        text: String,
        at date: Date
    ) -> RegisterSnapshot {
        RegisterSnapshot(
            id: id,
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    static func seedHistory(_ store: SwiftDataPutStore, count: Int) throws {
        for index in 0..<count {
            try store.saveRegister(
                historyRegister(
                    text: "history \(index)",
                    at: base.addingTimeInterval(Double(index))
                )
            )
        }
    }

    static func persistedCapacityUpdatedAt(
        of store: SwiftDataPutStore
    ) throws -> Date? {
        try ModelContext(store.container)
            .fetch(FetchDescriptor<AppSetting>())
            .first { $0.key == HistoryCapacity.settingKey }?
            .updatedAt
    }
}
