import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	func startSearchTextBackfillIfNeeded() {
		guard backfillTask == nil, !didCompleteSearchTextBackfill else {
			return
		}
		backfillError = nil
		let task = Task(priority: .utility) { [weak self] in
			guard let self else { return }
			await self.runSearchTextBackfill()
		}
		backfillTask = task
	}

	func ensureSearchTextBackfillCompleted() async throws {
		while true {
			try Task.checkCancellation()
			if didCompleteSearchTextBackfill { return }
			startSearchTextBackfillIfNeeded()
			guard let task = backfillTask else {
				if didCompleteSearchTextBackfill { return }
				if let backfillError { throw backfillError }
				continue
			}
			await withTaskCancellationHandler {
				await task.value
			} onCancel: {
				task.cancel()
			}
			try Task.checkCancellation()
			if didCompleteSearchTextBackfill { return }
			if let backfillError { throw backfillError }
			// A different cancelled waiter may have stopped the shared task;
			// a live caller retries from the remaining legacy rows.
		}
	}

	private func runSearchTextBackfill() async {
		do {
			try await performSearchTextBackfill()
			backfillError = nil
		} catch is CancellationError {
			backfillError = nil
		} catch {
			backfillError = error
		}
		backfillTask = nil
	}

	private func performSearchTextBackfill() async throws {
		try Task.checkCancellation()
		if try hasCompletionMarker() {
			didCompleteSearchTextBackfill = true
			return
		}

		var batchIndex = 0
		while true {
			try Task.checkCancellation()
			let batchIDs = try migrateNextBackfillBatch()
			guard !batchIDs.isEmpty else { break }
			batchIndex += 1
			if let backfillObserver {
				try await backfillObserver(
					SearchTextBackfillBatch(
						index: batchIndex,
						registerIDs: batchIDs
					)
				)
			}
			try Task.checkCancellation()
		}

		while true {
			try Task.checkCancellation()
			let remaining = try countLegacyRegisters()
			if remaining == 0 { break }
			let batchIDs = try migrateNextBackfillBatch()
			guard !batchIDs.isEmpty else {
				throw SearchTextBackfillError.rowsRemainAfterEmptyBatch(
					remaining
				)
			}
			batchIndex += 1
			if let backfillObserver {
				try await backfillObserver(
					SearchTextBackfillBatch(
						index: batchIndex,
						registerIDs: batchIDs
					)
				)
			}
			try Task.checkCancellation()
		}

		try Task.checkCancellation()
		try writeCompletionMarker()
		didCompleteSearchTextBackfill = true
	}
}

private enum SearchTextBackfillError: Error, Equatable {
	case rowsRemainAfterEmptyBatch(Int)
}
