import Foundation

/// Persisted-size policy for Registers, including opaque and managed bytes.
enum RegisterByteAccounting {
    nonisolated static let maxPersistedBytes = 100_000_000

    static func persistedBytes(
        snapshotPayload: Data?,
        localPayload: Data?,
        text: String?,
        additionalManagedBytes: Int = 0
    ) -> Int {
        persistedBytes(
            snapshotPayloadBytes: snapshotPayload?.count ?? 0,
            localPayloadBytes: localPayload?.count ?? 0,
            textBytes: text?.utf8.count ?? 0,
            additionalManagedBytes: additionalManagedBytes
        )
    }

    static func persistedBytes(
        snapshotPayloadBytes: Int,
        localPayloadBytes: Int,
        textBytes: Int,
        additionalManagedBytes: Int = 0
    ) -> Int {
        snapshotPayloadBytes + localPayloadBytes + textBytes + additionalManagedBytes
    }

    static func persistedBytes(for register: RegisterSnapshot) -> Int {
        persistedBytes(
            snapshotPayload: register.snapshotPayload,
            localPayload: register.localPayload,
            text: register.text
        )
    }

    static func exceedsLimit(
        snapshotPayload: Data?,
        localPayload: Data?,
        text: String?,
        limit: Int = maxPersistedBytes
    ) -> Bool {
        persistedBytes(
            snapshotPayload: snapshotPayload,
            localPayload: localPayload,
            text: text
        ) > limit
    }
}
