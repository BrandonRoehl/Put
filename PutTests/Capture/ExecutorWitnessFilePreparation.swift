import Foundation

@testable import Put

nonisolated struct ExecutorWitnessFilePreparation: FileCapturePreparing {
	let base: any FileCapturePreparing
	let witness: FilePreparationExecutorWitness

	@concurrent
	func prepare(_ input: FileCapturePreparationInput) async throws
		-> StagedFileCapture
	{
		witness.record(
			.prepare,
			.entry,
			isMainActor: #isolation is MainActor,
			input: input
		)
		do {
			let result = try await base.prepare(input)
			witness.record(
				.prepare,
				.exit,
				isMainActor: #isolation is MainActor
			)
			return result
		} catch {
			witness.record(
				.prepare,
				.exit,
				isMainActor: #isolation is MainActor
			)
			throw error
		}
	}

	@concurrent
	func finalize(_ staged: StagedFileCapture) async throws
		-> FinalizedFileCapture
	{
		witness.record(.finalize, .entry, isMainActor: #isolation is MainActor)
		do {
			let result = try await base.finalize(staged)
			witness.record(
				.finalize,
				.exit,
				isMainActor: #isolation is MainActor
			)
			return result
		} catch {
			witness.record(
				.finalize,
				.exit,
				isMainActor: #isolation is MainActor
			)
			throw error
		}
	}

	@concurrent
	func discardStaged(_ staged: StagedFileCapture) async {
		witness.record(
			.discardStaged,
			.entry,
			isMainActor: #isolation is MainActor
		)
		await base.discardStaged(staged)
		witness.record(
			.discardStaged,
			.exit,
			isMainActor: #isolation is MainActor
		)
	}

	@concurrent
	func discardFinalized(_ finalized: FinalizedFileCapture) async {
		witness.record(
			.discardFinalized,
			.entry,
			isMainActor: #isolation is MainActor
		)
		await base.discardFinalized(finalized)
		witness.record(
			.discardFinalized,
			.exit,
			isMainActor: #isolation is MainActor
		)
	}
}
