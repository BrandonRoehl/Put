import Foundation

@testable import Put

nonisolated struct CancellingAfterPrepareFilePreparation:
	FileCapturePreparing
{
	let base: any FileCapturePreparing

	@concurrent
	func prepare(_ input: FileCapturePreparationInput) async throws
		-> StagedFileCapture
	{
		let staged = try await base.prepare(input)
		withUnsafeCurrentTask { $0?.cancel() }
		return staged
	}

	@concurrent
	func finalize(_ staged: StagedFileCapture) async throws
		-> FinalizedFileCapture
	{
		try await base.finalize(staged)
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
