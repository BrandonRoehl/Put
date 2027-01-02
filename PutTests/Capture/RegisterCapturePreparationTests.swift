import AppKit
import Foundation
import Testing

@testable import Put

struct RegisterCapturePreparationTests {
	@Test func cancelledPreparationReturnsStorageFailedWithoutAdmission()
		async throws
	{
		let task = Task {
			while !Task.isCancelled {
				await Task.yield()
			}
			return await RegisterCapturePreparer().prepare(
				RegisterCapturePreparationInput(
					snapshot: .plainText("Cancelled")
				)
			)
		}
		task.cancel()
		#expect(await task.value == .storageFailed)

		let gate = PreparationGate()
		let harness = try CaptureHarness(
			preparation: GatedPreparation(
				base: RegisterCapturePreparer(),
				gate: gate
			)
		)
		harness.pasteboard.provide(.plainText("Cancelled after preparation"))
		let pollTask = Task { await harness.monitor.pollOnce() }
		await gate.waitUntilHeld()
		pollTask.cancel()
		await gate.release()
		let outcome = await pollTask.value

		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.registers().isEmpty)
	}

	@Test func preparationStorageFailureSkipsWithoutAdmissionOrNotice()
		async throws
	{
		let harness = try CaptureHarness(
			preparation: StorageFailingPreparation()
		)
		var outcomes: [CaptureOutcome] = []
		harness.monitor.onOutcome = { outcomes.append($0) }

		harness.pasteboard.provide(.plainText("encoding fails"))
		#expect(await harness.monitor.pollOnce() == .skipped(.storageFailed))
		#expect(try harness.store.registers().isEmpty)
		#expect(outcomes == [.skipped(.storageFailed)])
		#expect(harness.notices.specs.isEmpty)
	}
}
