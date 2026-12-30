import Foundation
import SwiftData

/// CloudKit-compatible projection of a sync-eligible RegisterBin.
@Model
final class ProjectedRegisterBin {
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

/// CloudKit-compatible projection of a sync-eligible Register.
/// Local-only payloads and Source-app details are intentionally absent.
@Model
final class ProjectedRegister {
    var id: UUID = UUID()
    var registerBinID: UUID?
    var kindRawValue: String = "text"
    var text: String?
    var payloadData: Data?
    var captureTime: Date?
    var entryTime: Date?
    var updatedAt: Date?

    init(
        id: UUID = UUID(),
        registerBinID: UUID? = nil,
        kindRawValue: String = RegisterKind.text.rawValue,
        text: String? = nil,
        payloadData: Data? = nil,
        captureTime: Date? = nil,
        entryTime: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.registerBinID = registerBinID
        self.kindRawValue = kindRawValue
        self.text = text
        self.payloadData = payloadData
        self.captureTime = captureTime
        self.entryTime = entryTime
        self.updatedAt = updatedAt
    }
}

/// The one synchronized setting: shared Clipboard History capacity.
@Model
final class ProjectedHistoryCapacity {
    var id: UUID = UUID()
    var capacity: Int = 1_000
    var updatedAt: Date?

    init(
        id: UUID = HistoryCapacity.projectedRecordID,
        capacity: Int = HistoryCapacity.defaultCount,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.capacity = capacity
        self.updatedAt = updatedAt
    }
}

/// Projection schema; opened with CloudKit automatic in production and `.none` in tests.
enum ProjectionSchema {
    static var schema: Schema {
        Schema([ProjectedRegisterBin.self, ProjectedRegister.self, ProjectedHistoryCapacity.self])
    }
}
