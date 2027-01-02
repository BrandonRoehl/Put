import Foundation

nonisolated struct ProjectionHistoryCapacityUpdate: Equatable, Sendable {
	var count: Int
	var updatedAt: Date?
}
