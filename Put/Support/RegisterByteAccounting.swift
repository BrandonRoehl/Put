import Foundation

/// Persisted-size policy for Registers, including opaque and managed bytes.
nonisolated enum RegisterByteAccounting {
    nonisolated static let maxPersistedBytes = 100_000_000

    static func persistedBytes(
        snapshotPayload: Data?,
        localPayload: Data?,
        text: String?,
        localMetadataPayload: Data? = nil,
        managedBytes: Int = 0,
        additionalManagedBytes: Int = 0
    ) -> Int {
        persistedBytes(
            snapshotPayloadBytes: snapshotPayload?.count ?? 0,
            localPayloadBytes: localPayload?.count ?? 0,
            textBytes: text?.utf8.count ?? 0,
            localMetadataBytes: localMetadataPayload?.count ?? 0,
            managedBytes: managedBytes,
            additionalManagedBytes: additionalManagedBytes
        )
    }

    static func persistedBytes(
        snapshotPayloadBytes: Int,
        localPayloadBytes: Int,
        textBytes: Int,
        localMetadataBytes: Int = 0,
        managedBytes: Int = 0,
        additionalManagedBytes: Int = 0
    ) -> Int {
        snapshotPayloadBytes + localPayloadBytes + textBytes + localMetadataBytes + managedBytes
            + additionalManagedBytes
    }

    static func persistedBytes(
        for register: RegisterSnapshot,
        additionalManagedBytes: Int = 0
    ) -> Int {
        persistedBytes(
            snapshotPayloadBytes: register.snapshotPayload?.count ?? 0,
            localPayloadBytes: register.localPayload?.count ?? 0,
            textBytes: register.text?.utf8.count ?? 0,
            localMetadataBytes: register.localMetadataPayload?.count ?? 0,
            managedBytes: register.managedByteCount,
            additionalManagedBytes: additionalManagedBytes
        ) + persistedFieldBytes(for: register)
    }

    static func persistedFieldBytes(for register: RegisterSnapshot) -> Int {
        register.kind.rawValue.utf8.count
            + (register.sourceAppBundleID?.utf8.count ?? 0)
            + (register.sourceAppName?.utf8.count ?? 0)
    }

    static func exceedsLimit(
        snapshotPayload: Data?,
        localPayload: Data?,
        text: String?,
        localMetadataPayload: Data? = nil,
        managedBytes: Int = 0,
        limit: Int = maxPersistedBytes
    ) -> Bool {
        persistedBytes(
            snapshotPayload: snapshotPayload,
            localPayload: localPayload,
            text: text,
            localMetadataPayload: localMetadataPayload,
            managedBytes: managedBytes
        ) > limit
    }
}
