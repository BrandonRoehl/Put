import Foundation

@testable import Put

nonisolated struct ExecutorWitnessPreparation: RegisterCapturePreparing {
	let base: any RegisterCapturePreparing
	let witness: PreparationExecutorWitness

	func prepare(
		_ input: RegisterCapturePreparationInput
	) async -> RegisterCapturePreparationOutcome {
		let entryIsolation = #isolation
		witness.recordEntry(input, isMainActor: entryIsolation is MainActor)
		let outcome = await base.prepare(input)
		let exitIsolation = #isolation
		witness.recordExit(isMainActor: exitIsolation is MainActor)
		return outcome
	}
}
