import Foundation
import SwiftData
import Testing
@testable import Put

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
                "ProjectedRegisterBin",
                "ProjectedRegister",
                "ProjectedHistoryCapacity",
            ]
        )

        let register = try #require(
            schema.entities.first { $0.name == "ProjectedRegister" }
        )
        #expect(register.attributesByName["localPayload"] == nil)
        #expect(register.attributesByName["isSyncEligible"] == nil)
        #expect(register.attributesByName["sourceAppBundleID"] == nil)
        #expect(register.attributesByName["sourceAppName"] == nil)
        #expect(register.attributesByName["snapshotPayload"] == nil)
        #expect(register.attributesByName["localMetadataPayload"] == nil)
        #expect(register.attributesByName["registerBinID"] != nil)

        let canonicalRegister = try #require(
            CanonicalSchema.schema.entities.first { $0.name == "Register" }
        )
        #expect(canonicalRegister.attributesByName["sourceAppBundleID"] != nil)
        #expect(canonicalRegister.attributesByName["sourceAppName"] != nil)
        #expect(canonicalRegister.attributesByName["snapshotPayload"] != nil)
        #expect(canonicalRegister.attributesByName["localMetadataPayload"] != nil)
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
            try store.saveRegisterBin(.clipboardHistory(updatedAt: StorageFixtures.timestamp))
            try store.saveRegister(
                RegisterSnapshot(
                    id: StorageFixtures.historyRegisterID,
                    registerBinID: RegisterBinIdentifiers.clipboardHistory,
                    kind: .text,
                    text: "Persisted",
                    sourceAppBundleID: "com.apple.Safari",
                    sourceAppName: "Safari",
                    snapshotPayload: Data("snapshot-bytes".utf8),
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
        #expect(try reopened.registerBin(id: RegisterBinIdentifiers.clipboardHistory) != nil)
        let persisted = try #require(try reopened.register(id: StorageFixtures.historyRegisterID))
        #expect(persisted.text == "Persisted")
        #expect(persisted.sourceAppBundleID == "com.apple.Safari")
        #expect(persisted.sourceAppName == "Safari")
        #expect(persisted.snapshotPayload == Data("snapshot-bytes".utf8))
        #expect(try reopened.historyCapacity() == 100)
    }
}
