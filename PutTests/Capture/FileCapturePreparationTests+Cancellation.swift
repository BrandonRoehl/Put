import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func cancellationBeforePrepareAndAfterStagingCleansWithoutAdmission()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let snapshot = FileTestFixtures.snapshot(files: [file])

		let preCancelledManaged = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent(
				"managed-precancelled",
				isDirectory: true
			)
		)
		let preCancelledService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: preCancelledManaged
		)
		let preCancelledStore = try makeStore()
		let preCancelledProcessor = makeProcessor(
			store: preCancelledStore,
			service: preCancelledService,
			mode: .storeCopies,
			filePreparation: PreCancelledFilePreparation(
				base: preCancelledService
			)
		)
		let preCancelledOutcome = try await Task {
			try await preCancelledProcessor.process(
				snapshot: snapshot,
				sourceApp: CaptureTestSupport.safari,
				at: base
			)
		}.value
		#expect(preCancelledOutcome == .skipped(.storageFailed))
		#expect(try preCancelledStore.registers().isEmpty)
		#expect(preCancelledManaged.recorded.isEmpty)

		let afterPrepareManaged = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent(
				"managed-after-prepare",
				isDirectory: true
			)
		)
		let afterPrepareService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: afterPrepareManaged
		)
		let witness = FilePreparationExecutorWitness()
		let afterPrepareStore = try makeStore()
		let afterPrepareProcessor = makeProcessor(
			store: afterPrepareStore,
			service: afterPrepareService,
			mode: .storeCopies,
			filePreparation: CancellingAfterPrepareFilePreparation(
				base: ExecutorWitnessFilePreparation(
					base: afterPrepareService,
					witness: witness
				)
			)
		)
		let afterPrepareOutcome = try await Task {
			try await afterPrepareProcessor.process(
				snapshot: snapshot,
				sourceApp: CaptureTestSupport.safari,
				at: base
			)
		}.value
		#expect(afterPrepareOutcome == .skipped(.storageFailed))
		#expect(try afterPrepareStore.registers().isEmpty)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: afterPrepareManaged.rootURL.path
			).isEmpty
		)
		#expect(
			afterPrepareManaged.recorded.map(\.operation).contains(.commit)
				== false
		)
		#expect(witness.recorded.contains { $0.phase == .discardStaged })
	}
}
