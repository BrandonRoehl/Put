import Foundation

/// Immutable canonical Register write with derived Search text prepared off MainActor.
///
/// `searchableText` is canonical-local only (ADR-0009) and never enters
/// `ProjectionSnapshot` (ADR-0005).
nonisolated struct PreparedRegisterWrite: Equatable, Sendable {
	let register: RegisterSnapshot
	let searchableText: String
}
