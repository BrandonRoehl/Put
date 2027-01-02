import Foundation

@testable import Put

nonisolated struct StorageFailingPreparation: RegisterCapturePreparing {
	func prepare(
		_ input: RegisterCapturePreparationInput
	) async -> RegisterCapturePreparationOutcome {
		.storageFailed
	}
}
