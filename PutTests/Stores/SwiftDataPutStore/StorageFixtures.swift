import Foundation
import SwiftData
@testable import Put

enum StorageFixtures {
    static let customBoardID = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
    static let historyRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
    static let customRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
    static let localOnlyRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000003")!
    static let timestamp = Date(timeIntervalSince1970: 1_700_000_000)

    static func makeStore(
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) throws -> SwiftDataPutStore {
        try SwiftDataPutStore(
            configuration: PutStoreConfiguration.canonical(inMemory: true),
            imageExportMaintenance: imageExportMaintenance
        )
    }

    /// Reads persisted state through a fresh ModelContext, bypassing the write context.
    static func persistedRegisters(of store: SwiftDataPutStore) throws -> [RegisterSnapshot] {
        try ModelContext(store.container)
            .fetch(FetchDescriptor<Register>())
            .map { RegisterSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.registers($0, $1) }
    }

    static func persistedRegisterBins(of store: SwiftDataPutStore) throws -> [RegisterBinSnapshot] {
        try ModelContext(store.container)
            .fetch(FetchDescriptor<RegisterBin>())
            .map { RegisterBinSnapshot(model: $0) }
            .sorted { StorageSnapshotSorting.boards($0, $1) }
    }

    /// Reads a persisted setting through a fresh ModelContext, bypassing the write context.
    static func persistedSetting(
        forKey key: String,
        of store: SwiftDataPutStore
    ) throws -> String? {
        try ModelContext(store.container)
            .fetch(FetchDescriptor<AppSetting>())
            .first { $0.key == key }?
            .value
    }

    static func seed(_ store: some PutStore) throws {
        try store.saveRegisterBin(.clipboardHistory(updatedAt: timestamp))
        try store.saveRegisterBin(
            RegisterBinSnapshot(
                id: customBoardID,
                name: "Work",
                colorName: RegisterBinPalette.blue.rawValue,
                orderIndex: 1,
                updatedAt: timestamp
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: historyRegisterID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: "Clipboard History text",
                isSyncEligible: true,
                captureTime: timestamp,
                entryTime: timestamp,
                updatedAt: timestamp
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: customRegisterID,
                registerBinID: customBoardID,
                kind: .link,
                text: "https://example.com",
                isSyncEligible: true,
                captureTime: timestamp,
                entryTime: timestamp,
                updatedAt: timestamp
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: localOnlyRegisterID,
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .image,
                localPayload: Data([0x89, 0x50, 0x4E, 0x47]),
                isSyncEligible: false,
                captureTime: timestamp,
                entryTime: timestamp,
                updatedAt: timestamp
            )
        )
        try store.setSetting("true", forKey: "launchAtLogin")
        try store.setSetting("false", forKey: "showMenuBarIcon")
        try store.setHistoryCapacity(100)
    }
}
