import Foundation
import SwiftData

/// Stable identities shared by the canonical store and the sync projection.
enum PutboardIdentifiers {
    static let clipboardHistory = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
}

/// The kinds of pasteboard snapshot a Register can hold.
enum RegisterKind: String, CaseIterable, Sendable {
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
}

/// Shared history-capacity rules and the projection's stable singleton identity.
enum HistoryCapacity {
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

    /// Single source of truth for whether a stored or remote count is valid.
    static func isAllowed(_ count: Int) -> Bool {
        allowedCounts.contains(count)
    }

    /// Returns the count unchanged when allowed, otherwise the default capacity.
    static func validated(_ count: Int) -> Int {
        isAllowed(count) ? count : defaultCount
    }
}

/// Canonical local Putboard: Clipboard History or a custom Putboard.
@Model
final class Putboard {
    var id: UUID = UUID()
    var isClipboardHistory: Bool = false
    var name: String = ""
    var colorHex: String?
    var orderIndex: Int = 0
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        isClipboardHistory: Bool = false,
        name: String = "",
        colorHex: String? = nil,
        orderIndex: Int = 0,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.isClipboardHistory = isClipboardHistory
        self.name = name
        self.colorHex = colorHex
        self.orderIndex = orderIndex
        self.updatedAt = updatedAt
    }
}

/// Canonical local Register. Ownership uses a stable Putboard UUID, not a relationship.
@Model
final class Register {
    var id: UUID = UUID()
    var putboardID: UUID?
    var kindRawValue: String = "text"
    var text: String?
    var sourceAppBundleID: String?
    var sourceAppName: String?
    var snapshotPayload: Data?
    var localPayload: Data?
    var localMetadataPayload: Data?
    var isSyncEligible: Bool = false
    var captureTime: Date?
    var entryTime: Date?
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        putboardID: UUID? = nil,
        kindRawValue: String = RegisterKind.text.rawValue,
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
        self.putboardID = putboardID
        self.kindRawValue = kindRawValue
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
}

/// Canonical app setting. Only `historyCapacity` is ever projected.
@Model
final class AppSetting {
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
enum CanonicalSchema {
    static var schema: Schema {
        Schema([Putboard.self, Register.self, AppSetting.self])
    }
}
