import Foundation
import Testing

@testable import Put

struct FileAccountingTests {
    @Test func accountingIncludesLocalPayloadMetadataAndManagedBytes() throws {
        let snapshot = PasteboardSnapshot.plainText("x")
        let snapshotPayload = try JSONEncoder().encode(snapshot)
        let metadata = LocalRegisterMetadata(
            storageMode: .storeCopies,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "a.bin",
                    originalPath: "/tmp/a.bin",
                    kind: .managedCopy(relativePath: "group/0/a.bin"),
                    managedByteCount: 37
                )
            ]
        )
        let metadataPayload = try JSONEncoder().encode(metadata)
        let localPayload = Data([1, 2, 3])
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .files,
            text: "x",
            sourceAppBundleID: "com.apple.finder",
            sourceAppName: "Finder",
            snapshotPayload: snapshotPayload,
            localPayload: localPayload,
            localMetadataPayload: metadataPayload,
            isSyncEligible: false
        )
        let expected =
            snapshotPayload.count + localPayload.count + 1
            + metadataPayload.count + 37
            + RegisterByteAccounting.persistedFieldBytes(for: register)
        #expect(RegisterByteAccounting.persistedBytes(for: register) == expected)
        #expect(
            RegisterByteAccounting.persistedBytes(for: register, additionalManagedBytes: 10)
                == expected + 10
        )
        #expect(
            RegisterByteAccounting.persistedBytes(
                snapshotPayload: snapshotPayload,
                localPayload: localPayload,
                text: "x",
                localMetadataPayload: metadataPayload,
                managedBytes: 37
            ) == snapshotPayload.count + 3 + 1 + metadataPayload.count + 37
        )
        let withoutFields =
            snapshotPayload.count + localPayload.count + 1
            + metadataPayload.count + 37
        #expect(
            RegisterByteAccounting.exceedsLimit(
                snapshotPayload: snapshotPayload,
                localPayload: localPayload,
                text: "x",
                localMetadataPayload: metadataPayload,
                managedBytes: 37,
                limit: withoutFields - 1
            )
        )
        #expect(
            !RegisterByteAccounting.exceedsLimit(
                snapshotPayload: snapshotPayload,
                localPayload: localPayload,
                text: "x",
                localMetadataPayload: metadataPayload,
                managedBytes: 37,
                limit: withoutFields
            )
        )
        #expect(register.isProjectionEligible == false)
    }

    @Test func metadataBearingFileRegisterNeverProjectsEvenIfMarkedEligible() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory())
        let metadata = LocalRegisterMetadata(
            storageMode: .reference,
            files: [
                FileReferenceMetadata(
                    itemIndex: 0,
                    representationIndex: 0,
                    elementIndex: 0,
                    displayName: "doc.txt",
                    originalPath: "/tmp/doc.txt",
                    kind: .managedCopy(relativePath: "unused")
                )
            ]
        )
        try store.saveRegister(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .files,
                text: "/tmp/doc.txt",
                localMetadataPayload: try JSONEncoder().encode(metadata),
                isSyncEligible: true
            )
        )
        #expect(try store.projectionSnapshot().registers.isEmpty)
    }
}
