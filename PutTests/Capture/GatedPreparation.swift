import Foundation

@testable import Put

nonisolated struct GatedPreparation: RegisterCapturePreparing {
	let base: any RegisterCapturePreparing
	let gate: PreparationGate

	func prepare(
		_ input: RegisterCapturePreparationInput
	) async -> RegisterCapturePreparationOutcome {
		let outcome = await base.prepare(input)
		await gate.hold()
		return outcome
	}
}
