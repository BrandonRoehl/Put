import Foundation

@testable import Put

/// Persistence preparation double that always throws `CancellationError`.
nonisolated struct CancellingPersistencePreparation:
	RegisterPersistencePreparing
{
	@concurrent
	func prepare(
		_ input: RegisterPersistencePreparationInput
	) async throws -> PreparedRegisterWrite {
		throw CancellationError()
	}
}
