import Foundation

/// Truthful automatic iCloud Sync states Put can report.
enum SyncStatus: Equatable, Sendable {
    case off
    case on
    case iCloudUnavailable
    case setupFailed

    var label: String {
        switch self {
        case .off:
            "Off"
        case .on:
            "On"
        case .iCloudUnavailable:
            "iCloud unavailable"
        case .setupFailed:
            "CloudKit container/setup failure"
        }
    }

    var isError: Bool {
        self == .iCloudUnavailable || self == .setupFailed
    }
}
