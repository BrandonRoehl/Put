import Foundation

/// Immutable input to off-MainActor canonical persistence preparation.
///
/// Callers that already decoded `capturedSnapshot` or `localMetadata` pass the
/// values here so no snapshot or metadata decoding repeats on MainActor. Nil
/// values fall back to decoding the Register's encoded payloads off MainActor.
nonisolated struct RegisterPersistencePreparationInput: Equatable, Sendable {
	let register: RegisterSnapshot
	let capturedSnapshot: PasteboardSnapshot?
	let localMetadata: LocalRegisterMetadata?

	init(
		register: RegisterSnapshot,
		capturedSnapshot: PasteboardSnapshot? = nil,
		localMetadata: LocalRegisterMetadata? = nil
	) {
		self.register = register
		self.capturedSnapshot = capturedSnapshot
		self.localMetadata = localMetadata
	}
}

/// Pure preparation seam that derives the exact Search text used for both
/// admission byte accounting and canonical persistence.
nonisolated protocol RegisterPersistencePreparing: Sendable {
	@concurrent
	func prepare(
		_ input: RegisterPersistencePreparationInput
	) async throws -> PreparedRegisterWrite
}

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
