import Foundation

/// Pure preparation seam that derives the exact Search text used for both
/// admission byte accounting and canonical persistence.
nonisolated protocol RegisterPersistencePreparing: Sendable {
	@concurrent
	func prepare(
		_ input: RegisterPersistencePreparationInput
	) async throws -> PreparedRegisterWrite
}
