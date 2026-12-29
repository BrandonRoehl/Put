import Foundation
import SwiftData
import Testing
@testable import Put

@MainActor
struct StorageModelTests {
    @Test func schemasAreCloudKitCompatibleAndRelationshipFree() {
        for schema in [CanonicalSchema.schema, ProjectionSchema.schema] {
            #expect(!schema.entities.isEmpty)
            for entity in schema.entities {
                #expect(entity.uniquenessConstraints.isEmpty)
                #expect(entity.relationships.isEmpty)
                for attribute in entity.attributes {
                    #expect(!attribute.isUnique)
                    #expect(attribute.isOptional || attribute.defaultValue != nil)
                }
            }
        }
    }

    @Test func projectionSchemaStructurallyExcludesLocalOnlyFieldsAndOtherSettings() throws {
        let schema = ProjectionSchema.schema
        let names = Set(schema.entities.map(\.name))
        #expect(
            names == [
                "ProjectedPutboard",
                "ProjectedRegister",
                "ProjectedHistoryCapacity",
            ]
        )

        let register = try #require(
            schema.entities.first { $0.name == "ProjectedRegister" }
        )
        #expect(register.attributesByName["localPayload"] == nil)
        #expect(register.attributesByName["isSyncEligible"] == nil)
        #expect(register.attributesByName["putboardID"] != nil)
    }

    @Test func canonicalConfigurationAlwaysDisablesCloudKit() {
        let inMemory = PutStoreConfiguration.canonical(inMemory: true)
        #expect(inMemory.isStoredInMemoryOnly)
        #expect(String(describing: inMemory).contains("_none: true"))
        #expect(String(describing: inMemory).contains("_automatic: false"))

        let diskURL = URL(fileURLWithPath: "/tmp/PutCanonicalConfigProbe.store")
        let disk = PutStoreConfiguration.canonical(url: diskURL)
        #expect(!disk.isStoredInMemoryOnly)
        #expect(String(describing: disk).contains("_none: true"))
    }

    @Test func projectionConfigurationUsesAutomaticOnlyWhenEnabled() {
        let production = PutStoreConfiguration.projection(cloudKitEnabled: true)
        #expect(!production.isStoredInMemoryOnly)
        #expect(String(describing: production).contains("_automatic: true"))
        #expect(String(describing: production).contains("_none: false"))

        let test = PutStoreConfiguration.projection(inMemory: true, cloudKitEnabled: false)
        #expect(test.isStoredInMemoryOnly)
        #expect(String(describing: test).contains("_none: true"))
        #expect(String(describing: test).contains("_automatic: false"))

        let safeInMemory = PutStoreConfiguration.projection(
            inMemory: true,
            cloudKitEnabled: true
        )
        #expect(safeInMemory.isStoredInMemoryOnly)
        #expect(String(describing: safeInMemory).contains("_none: true"))
        #expect(String(describing: safeInMemory).contains("_automatic: false"))
    }

    @Test func canonicalStorePersistsToDiskWithCloudKitDisabled() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutStorage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = directory.appendingPathComponent("canonical.store")
        let configuration = PutStoreConfiguration.canonical(url: url)
        do {
            let store = try SwiftDataPutStore(configuration: configuration)
            try store.savePutboard(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
            try store.saveRegister(
                RegisterSnapshot(
                    id: StorageFixtures.historyRegisterID,
                    putboardID: PutboardIdentifiers.clipboardHistory,
                    kind: .text,
                    text: "Persisted",
                    isSyncEligible: true,
                    captureTime: StorageFixtures.timestamp,
                    entryTime: StorageFixtures.timestamp
                )
            )
            try store.setHistoryCapacity(100)
        }

        let reopened = try SwiftDataPutStore(
            configuration: PutStoreConfiguration.canonical(url: url)
        )
        #expect(try reopened.putboard(id: PutboardIdentifiers.clipboardHistory) != nil)
        #expect(try reopened.register(id: StorageFixtures.historyRegisterID)?.text == "Persisted")
        #expect(try reopened.historyCapacity() == 100)
    }
}
