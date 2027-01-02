import Foundation

@testable import Put

nonisolated struct FailingFinalizeFilePreparation: FileCapturePreparing {
	let base: any FileCapturePreparing

	@concurrent
	func prepare(_ input: FileCapturePreparationInput) async throws
		-> StagedFileCapture
	{
		try await base.prepare(input)
	}

	@concurrent
	func finalize(_ staged: StagedFileCapture) async throws
		-> FinalizedFileCapture
	{
		throw FilePreparationInjectedError.failed
	}

	@concurrent
	func discardStaged(_ staged: StagedFileCapture) async {
		await base.discardStaged(staged)
	}

	@concurrent
	func discardFinalized(_ finalized: FinalizedFileCapture) async {
		await base.discardFinalized(finalized)
	}
}
