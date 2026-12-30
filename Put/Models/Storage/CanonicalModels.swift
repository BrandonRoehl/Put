import Foundation
import SwiftData

/// Stable identities shared by the canonical store and the sync projection.
nonisolated enum RegisterBinIdentifiers {
    static let clipboardHistory = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
}

/// The kinds of pasteboard snapshot a Register can hold.
nonisolated enum RegisterKind: String, CaseIterable, Hashable, Sendable {
    case text
    case richText
    case link
    case image
    case files

    /// Only text, rich text, and links are eligible for the CloudKit projection.
    var supportsSync: Bool {
        switch self {
        case .text, .richText, .link:
            true
        case .image, .files:
            false
        }
    }

    /// Filter label used by the Search filter popover.
    var displayName: String {
        switch self {
        case .text:
            "Text"
        case .richText:
            "Rich Text"
        case .link:
            "Link"
        case .image:
            "Image"
        case .files:
            "Files"
        }
    }
}

/// Shared history-capacity rules and the projection's stable singleton identity.
nonisolated enum HistoryCapacity {
    static let settingKey = "historyCapacity"
    static let defaultCount = 1_000
    static let allowedCounts = [100, 1_000, 10_000, 100_000]
    static let labels = ["100", "1,000", "10,000", "100,000"]
    static let projectedRecordID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    static func label(for count: Int) -> String {
        guard let index = allowedCounts.firstIndex(of: count) else {
            return String(count)
        }
        return labels[index]
    }

    static func index(for count: Int) -> Int {
        allowedCounts.firstIndex(of: count) ?? allowedCounts.firstIndex(of: defaultCount) ?? 0
    }
}

/// Canonical local RegisterBin: Clipboard History or a custom RegisterBin.
@Model
nonisolated final class RegisterBin {
    var id: UUID = UUID()
    var isClipboardHistory: Bool = false
    var name: String = ""
    var colorName: String?
    var orderIndex: Int = 0
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        isClipboardHistory: Bool = false,
        name: String = "",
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
}

/// Canonical local Register. Ownership uses a stable RegisterBin UUID, not a relationship.
@Model
nonisolated final class Register {
    var id: UUID = UUID()
    var registerBinID: UUID?
    var kindRawValue: String = "text"
    var text: String?
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var snapshotPayload: Data?
    var localPayload: Data?
    var localMetadataPayload: Data?
    /// Derived searchable text for lightweight listing; nil on legacy rows until backfilled.
    var searchableText: String?
    var isSyncEligible: Bool = false
    var captureTime: Date?
    var entryTime: Date?
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        registerBinID: UUID? = nil,
        kindRawValue: String = RegisterKind.text.rawValue,
        text: String? = nil,
        sourceAppBundleID: String? = nil,
        sourceAppName: String? = nil,
        snapshotPayload: Data? = nil,
        localPayload: Data? = nil,
        localMetadataPayload: Data? = nil,
        searchableText: String? = nil,
        isSyncEligible: Bool = false,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.registerBinID = registerBinID
        self.kindRawValue = kindRawValue
        self.text = text
        self.sourceAppBundleID = sourceAppBundleID
        self.sourceAppName = sourceAppName
        self.snapshotPayload = snapshotPayload
        self.localPayload = localPayload
        self.localMetadataPayload = localMetadataPayload
        self.searchableText = searchableText
        self.isSyncEligible = isSyncEligible
        self.captureTime = captureTime
        self.entryTime = entryTime
        self.updatedAt = updatedAt
    }
}

/// Canonical app setting. Only `historyCapacity` is ever projected.
@Model
nonisolated final class AppSetting {
    var key: String = ""
    var value: String = ""
    var updatedAt: Date?

    init(key: String = "", value: String = "", updatedAt: Date? = nil) {
        self.key = key
        self.value = value
        self.updatedAt = updatedAt
    }
}

/// Canonical local schema; always opened with CloudKit disabled.
nonisolated enum CanonicalSchema {
    static var schema: Schema {
        Schema([RegisterBin.self, Register.self, AppSetting.self])
    }
}
