import Foundation
import Testing

@testable import Put

extension RegisterPersistencePreparationTests {
	@Test
	func persistencePreparationCancellationCleansStagedFilesWithoutAdmission()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile(
			"doc.txt",
			in: root,
			bytes: Data("doc bytes".utf8)
		)
		let harness = try FileCaptureHarness(
			storageMode: .storeCopies,
			persistencePreparation: CancellingPersistencePreparation()
		)

		let outcome = try await harness.processor.process(
			snapshot: FileTestFixtures.snapshot(files: [file]),
			sourceApp: CaptureTestSupport.safari,
			at: CaptureTestSupport.baseTime
		)

		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.registers().isEmpty)
		#expect(harness.managedChildren.isEmpty)
	}

	@Test
	func duplicateCoalescingPreparationCancellationLeavesNewestUnchanged()
		async throws
	{
		let harness = try CaptureHarness(
			persistencePreparation: CancellingPersistencePreparation()
		)
		let base = CaptureTestSupport.baseTime
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "A",
			sourceAppName: "Safari",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("A")
			),
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		try harness.store.saveRegister(register)
		let original = try #require(try harness.store.register(id: register.id))

		let outcome = try await harness.processor.process(
			snapshot: .plainText("A"),
			sourceApp: CaptureTestSupport.notes,
			at: base.addingTimeInterval(30)
		)

		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.register(id: register.id) == original)
		#expect(
			try harness.store.fetchRegister(id: register.id)?.searchableText
				== "A\nSafari"
		)
	}
}
