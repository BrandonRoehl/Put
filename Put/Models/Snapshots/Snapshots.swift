import Foundation

/// Stable-ID snapshot of a canonical RegisterBin, safe to project.
nonisolated struct RegisterBinSnapshot: Equatable, Sendable {
    var id: UUID
    var isClipboardHistory: Bool
    var name: String
    var colorName: String?
    var orderIndex: Int
    var updatedAt: Date?

    init(
        id: UUID,
        isClipboardHistory: Bool = false,
        name: String,
        colorName: String? = nil,
        orderIndex: Int = 0,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.isClipboardHistory = isClipboardHistory
        self.name = name
        self.colorName = colorName
        self.orderIndex = orderIndex
        self.updatedAt = updatedAt
    }

    static func clipboardHistory(updatedAt: Date? = nil) -> RegisterBinSnapshot {
        RegisterBinSnapshot(
            id: RegisterBinIdentifiers.clipboardHistory,
            isClipboardHistory: true,
            name: "Clipboard History",
            orderIndex: 0,
            updatedAt: updatedAt
        )
    }
}

/// Shared Register kind labels and count wording for cards and toasts.
nonisolated enum RegisterContentNaming {
    static func kindLabel(kind: RegisterKind, fileCount: Int) -> String {
        switch kind {
        case .text:
            return "Text"
        case .richText:
            return "Rich Text"
        case .link:
            return "Link"
        case .image:
            return "Image"
        case .files:
            return fileCount > 1 ? "Files" : "File"
        }
    }

    static func kindName(kind: RegisterKind, sentenceCase: Bool) -> String {
        switch kind {
        case .text:
            return "Text"
        case .richText:
            return sentenceCase ? "Rich text" : "Rich Text"
        case .link:
            return "Link"
        case .image:
            return "Image"
        case .files:
            return "File"
        }
    }

    static func fileCountText(_ fileCount: Int) -> String {
        let count = max(fileCount, 1)
        return count == 1 ? "1 file" : "\(count) files"
    }

    static func imageCountText(_ imageCount: Int) -> String {
        let count = max(imageCount, 1)
        return count == 1 ? "1 image" : "\(count) images"
    }

    static func itemCountText(_ itemCount: Int) -> String {
        "\(itemCount) items"
    }

    static func toastNoun(
        kind: RegisterKind,
        itemCount: Int,
        allFiles: Bool,
        allImages: Bool,
        fileCount: Int,
        imageCount: Int
    ) -> String {
        if allFiles {
            let count = max(fileCount, 1)
            return count > 1 ? "\(count) files" : "File"
        }
        if allImages {
            let count = max(imageCount, 1)
            return count > 1 ? "\(count) images" : "Image"
        }
        if itemCount > 1 {
            return itemCountText(itemCount)
        }
        return kindName(kind: kind, sentenceCase: true)
    }
}

/// Canonical Register snapshot, including local-only fields that never project.
nonisolated struct RegisterSnapshot: Equatable, Sendable {
    var id: UUID
    var registerBinID: UUID?
    var kind: RegisterKind
    var text: String?
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var snapshotPayload: Data?
    var localPayload: Data?
    var localMetadataPayload: Data?
    var isSyncEligible: Bool
    var captureTime: Date?
    var entryTime: Date?
    var updatedAt: Date?

    init(
        id: UUID,
        registerBinID: UUID?,
        kind: RegisterKind,
        text: String? = nil,
        sourceAppBundleID: String? = nil,
        sourceAppName: String? = nil,
        snapshotPayload: Data? = nil,
        localPayload: Data? = nil,
        localMetadataPayload: Data? = nil,
        isSyncEligible: Bool = false,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.registerBinID = registerBinID
        self.kind = kind
        self.text = text
        self.sourceAppBundleID = sourceAppBundleID
        self.sourceAppName = sourceAppName
        self.snapshotPayload = snapshotPayload
        self.localPayload = localPayload
        self.localMetadataPayload = localMetadataPayload
        self.isSyncEligible = isSyncEligible
        self.captureTime = captureTime
        self.entryTime = entryTime
        self.updatedAt = updatedAt
    }

    var isProjectionEligible: Bool {
        isSyncEligible && kind.supportsSync && localPayload == nil
            && localMetadataPayload == nil
    }

    var capturedSnapshot: PasteboardSnapshot? {
        guard let snapshotPayload else { return nil }
        return try? JSONDecoder().decode(PasteboardSnapshot.self, from: snapshotPayload)
    }

    /// Sanitized snapshot containing only sync-safe representations, encoded for projection.
    var syncSafeSnapshotPayload: Data? {
        guard let safe = capturedSnapshot?.syncSafe else { return nil }
        // Stable key order keeps repeated projection snapshots equal.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(safe)
    }

    var persistedByteCount: Int {
        RegisterByteAccounting.persistedBytes(for: self)
    }
}

/// Snapshot of a sync-eligible Register; carries no local-only payload.
nonisolated struct ProjectedRegisterSnapshot: Equatable, Sendable {
    var id: UUID
    var registerBinID: UUID?
    var kind: RegisterKind
    var text: String?
    var payloadData: Data?
    var captureTime: Date?
    var entryTime: Date?
    var updatedAt: Date?

    init(
        id: UUID,
        registerBinID: UUID?,
        kind: RegisterKind,
        text: String? = nil,
        payloadData: Data? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.registerBinID = registerBinID
        self.kind = kind
        self.text = text
        self.payloadData = payloadData
        self.captureTime = captureTime
        self.entryTime = entryTime
        self.updatedAt = updatedAt
    }
}

/// Complete projection payload: eligible RegisterBins, Registers, and history capacity.
nonisolated struct ProjectionSnapshot: Equatable, Sendable {
    var registerBins: [RegisterBinSnapshot]
    var registers: [ProjectedRegisterSnapshot]
    var historyCapacity: Int
    var historyCapacityUpdatedAt: Date?

    init(
        registerBins: [RegisterBinSnapshot],
        registers: [ProjectedRegisterSnapshot],
        historyCapacity: Int = HistoryCapacity.defaultCount,
        historyCapacityUpdatedAt: Date? = nil
    ) {
        self.registerBins = registerBins
        self.registers = registers
        self.historyCapacity = historyCapacity
        self.historyCapacityUpdatedAt = historyCapacityUpdatedAt
    }
}
