import Foundation
import SwiftData
@testable import Put

enum StorageFixtures {
    static let customBoardID = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
    static let historyRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000001")!
    static let customRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000002")!
    static let localOnlyRegisterID = UUID(uuidString: "20000000-0000-0000-0000-000000000003")!
    static let timestamp = Date(timeIntervalSince1970: 1_700_000_000)

    static func makeStore() throws -> SwiftDataPutStore {
        try SwiftDataPutStore(
            configuration: PutStoreConfiguration.canonical(inMemory: true)
        )
    }

    static func seed(_ store: some PutStore) throws {
        try store.savePutboard(.clipboardHistory(updatedAt: timestamp))
        try store.savePutboard(
            PutboardSnapshot(
                id: customBoardID,
                name: "Work",
                colorName: PutboardPalette.blue.rawValue,
                orderIndex: 1,
                updatedAt: timestamp
            )
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: historyRegisterID,
                putboardID: PutboardIdentifiers.clipboardHistory,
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
                putboardID: customBoardID,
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
                putboardID: PutboardIdentifiers.clipboardHistory,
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
