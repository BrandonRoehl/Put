import Foundation

/// Result of staging or confirming a History capacity change.
enum HistoryCapacityApplyResult: Equatable, Sendable {
	case unchanged
	case committed
	case confirmationRequired(HistoryCapacityConfirmation)
	case staleProposal
	case failed
}
