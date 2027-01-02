import AppKit
import Foundation
import Testing

@testable import Put

extension RegisterCapturePreparationTests {
	@Test func preparationSuspendsBeforeMainActorAdmission() async throws {
		let gate = PreparationGate()
		let harness = try CaptureHarness(
			preparation: GatedPreparation(
				base: RegisterCapturePreparer(),
				gate: gate
			)
		)
		harness.pasteboard.provide(.plainText("held off main"))

		let pollTask = Task { await harness.monitor.pollOnce() }
		await gate.waitUntilHeld()
		#expect(try harness.store.registers().isEmpty)

		await gate.release()
		let outcome = await pollTask.value
		let registerID = try #require(outcome?.registerID)
		#expect(
			try harness.store.clipboardHistoryRegisters().map(\.id) == [
				registerID
			]
		)
		#expect(
			try harness.store.register(id: registerID)?.text == "held off main"
		)
	}

	@Test func changedPasteboardRetriesBeforePreparingNewestSnapshot()
		async throws
	{
		let witness = PreparationExecutorWitness()
		let harness = try CaptureHarness(
			preparation: ExecutorWitnessPreparation(
				base: RegisterCapturePreparer(),
				witness: witness
			)
		)
		let newest = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data("newest".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("newest".utf8)
				),
			])
		])
		harness.pasteboard.provide(.plainText("stale"))
		var raced = false
		harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
			guard !raced else { return }
			raced = true
			pasteboard?.snapshot = newest
			pasteboard?.changeCount += 1
		}

		let outcome = await harness.monitor.pollOnce()
		let registerID = try #require(outcome?.registerID)
		#expect(harness.pasteboard.readCount == 2)
		#expect(witness.entryCount == 1)
		#expect(
			witness.inputs == [
				RegisterCapturePreparationInput(snapshot: newest)
			]
		)
		#expect(witness.enteredOnMainActor == [false])
		#expect(
			try harness.store.register(id: registerID)?.capturedSnapshot
				== newest
		)
	}
}
