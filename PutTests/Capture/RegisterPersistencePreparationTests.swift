import Foundation
import Testing

@testable import Put

struct RegisterPersistencePreparationTests {
	@Test
	func preparerUsesProvidedDecodedValuesWithoutDecodingPayloads() async throws
	{
		let snapshot = PasteboardSnapshot.plainText("Provided Body")
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Provided File.pdf",
					originalPath: "/tmp/Provided File.pdf",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .files,
			text: "Provided Body",
			sourceAppName: "Notes",
			snapshotPayload: Data("invalid snapshot".utf8),
			localMetadataPayload: Data("invalid metadata".utf8),
			isSyncEligible: false
		)
		let prepared = try await RegisterPersistencePreparer().prepare(
			RegisterPersistencePreparationInput(
				register: register,
				capturedSnapshot: snapshot,
				localMetadata: metadata
			)
		)
		#expect(prepared.register == register)
		#expect(
			prepared.searchableText
				== "Provided Body\nProvided File.pdf\nNotes"
		)
	}

	@Test
	func capturePersistencePreparationRunsOffMainActor() async throws {
		let witness = RegisterPersistencePreparationWitness()
		witness.install(RegisterPersistencePreparer())
		let harness = try CaptureHarness(persistencePreparation: witness)
		let outcome = await harness.copy(
			"Off main",
			at: CaptureTestSupport.baseTime,
			app: CaptureTestSupport.notes
		)
		let registerID = try #require(outcome?.registerID)
		#expect(witness.entryCount == 1)
		#expect(witness.enteredOnMainActor == [false])
		#expect(witness.exitedOnMainActor == [false])
		let input = try #require(witness.inputs.first)
		#expect(input.register.sourceAppName == "Notes")
		#expect(input.capturedSnapshot == .plainText("Off main"))
		#expect(input.localMetadata == nil)
		let persisted = try #require(try harness.store.register(id: registerID))
		#expect(persisted.searchableText == "Off main\nNotes")
		#expect(
			try #require(try harness.store.fetchRegister(id: registerID))?
				.searchableText == "Off main\nNotes"
		)
	}

	@Test
	func newCaptureCancelledAfterPersistencePreparationCleansStagedFiles()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile(
			"doc.txt",
			in: root,
			bytes: Data("doc bytes".utf8)
		)
		let witness = RegisterPersistencePreparationWitness()
		witness.install(RegisterPersistencePreparer())
		witness.setCancelAfterPrepare(true)
		let harness = try FileCaptureHarness(
			storageMode: .storeCopies,
			persistencePreparation: witness
		)
		let outcome = await Task {
			await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file])
			)
		}.value
		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.registers().isEmpty)
		#expect(harness.managedChildren.isEmpty)
		#expect(witness.enteredOnMainActor == [false])
		#expect(witness.exitedOnMainActor == [false])
	}

	@Test
	func duplicateCoalescingRejectsStaleNewestAfterPreparation() async throws {
		let witness = RegisterPersistencePreparationWitness()
		witness.install(RegisterPersistencePreparer())
		let harness = try CaptureHarness(persistencePreparation: witness)
		let base = CaptureTestSupport.baseTime
		let firstID = try #require(
			(await harness.copy(
				"A",
				at: base,
				app: CaptureTestSupport.safari
			))?.registerID
		)
		let original = try #require(try harness.store.register(id: firstID))
		witness.setGate(true)
		let duplicateTask = Task {
			await harness.copy(
				"A",
				at: base.addingTimeInterval(30),
				app: CaptureTestSupport.notes
			)
		}
		await witness.waitForRequest(1)
		let newerID = UUID()
		try harness.store.saveRegister(
			RegisterSnapshot(
				id: newerID,
				registerBinID: RegisterBinIdentifiers.clipboardHistory,
				kind: .text,
				text: "B",
				snapshotPayload: try JSONEncoder().encode(
					PasteboardSnapshot.plainText("B")
				),
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(40),
				entryTime: base.addingTimeInterval(40),
				updatedAt: base.addingTimeInterval(40)
			)
		)
		witness.release(1)
		let outcome = await duplicateTask.value
		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.register(id: firstID) == original)
		#expect(
			try harness.store.fetchRegister(id: firstID)?.searchableText
				== "A\nSafari"
		)
		#expect(try harness.store.register(id: newerID) != nil)
		#expect(try harness.store.registers().count == 2)
		#expect(witness.enteredOnMainActor.allSatisfy { !$0 })
		#expect(witness.exitedOnMainActor.allSatisfy { !$0 })
	}

	@Test
	func duplicateCoalescingCancelledAfterPreparationDoesNotSave()
		async throws
	{
		let witness = RegisterPersistencePreparationWitness()
		witness.install(RegisterPersistencePreparer())
		let harness = try CaptureHarness(persistencePreparation: witness)
		let base = CaptureTestSupport.baseTime
		let firstID = try #require(
			(await harness.copy(
				"A",
				at: base,
				app: CaptureTestSupport.safari
			))?.registerID
		)
		let original = try #require(try harness.store.register(id: firstID))
		witness.setCancelAfterPrepare(true)
		let outcome = await Task {
			await harness.copy(
				"A",
				at: base.addingTimeInterval(30),
				app: CaptureTestSupport.notes
			)
		}.value
		#expect(outcome == .skipped(.storageFailed))
		#expect(try harness.store.register(id: firstID) == original)
		#expect(
			try harness.store.fetchRegister(id: firstID)?.searchableText
				== "A\nSafari"
		)
	}
}
