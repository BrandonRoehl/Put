import Foundation

nonisolated enum SyncReconciliationOutcome: Equatable, Sendable {
	case completed
	case superseded
}
