import Foundation

/// Default persistence preparation using already decoded values when available.
nonisolated struct RegisterPersistencePreparer: RegisterPersistencePreparing {
	@concurrent
	func prepare(
		_ input: RegisterPersistencePreparationInput
	) async throws -> PreparedRegisterWrite {
		try Task.checkCancellation()
		let capturedSnapshot =
			input.capturedSnapshot ?? input.register.capturedSnapshot
		let localMetadata =
			input.localMetadata ?? input.register.localMetadata
		try Task.checkCancellation()
		let searchableText = input.register.searchableText(
			capturedSnapshot: capturedSnapshot,
			localMetadata: localMetadata
		)
		try Task.checkCancellation()
		return PreparedRegisterWrite(
			register: input.register,
			searchableText: searchableText
		)
	}
}
