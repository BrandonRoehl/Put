import Foundation

nonisolated struct SearchFilterSourceAppRow: Identifiable, Equatable, Sendable {
	let option: SearchSourceAppOption
	let label: SearchFilterOptionLabel

	var id: SourceAppFilterID { option.id }
}
