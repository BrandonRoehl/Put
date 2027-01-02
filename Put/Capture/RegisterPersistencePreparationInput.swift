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
