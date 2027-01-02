import Foundation

/// One Search filter row built from the store's current accessible options.
nonisolated struct SearchFilterBinRow: Identifiable, Equatable, Sendable {
	let board: RegisterBinSnapshot
	let label: SearchFilterOptionLabel

	var id: UUID { board.id }
}
