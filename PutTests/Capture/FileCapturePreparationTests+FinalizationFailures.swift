import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func finalizationFailureCleansStagingAndAdmitsNoPartialRegister()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		managed.failCommit = true
		let service = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: managed
		)
		let witness = FilePreparationExecutorWitness()
		let store = try makeStore()
		let processor = makeProcessor(
			store: store,
			service: service,
			mode: .storeCopies,
			filePreparation: ExecutorWitnessFilePreparation(
				base: service,
				witness: witness
			)
		)
		let outcome = try await processor.process(
			snapshot: FileTestFixtures.snapshot(files: [file]),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(outcome == .skipped(.storageFailed))
		#expect(try store.registers().isEmpty)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: managed.rootURL.path
			).isEmpty
		)
		let events = witness.recorded
		#expect(
			events.contains { $0.phase == .finalize && $0.boundary == .exit }
		)
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(events.allSatisfy { !$0.isMainActor })
	}

	@Test func finalizationFailurePreservesPreExistingManagedGroup()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile(
			"new.txt",
			in: root,
			bytes: Data("new".utf8)
		)
		let managed = ManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		let groupID = UUID()
		let existingGroup = managed.groupURL(for: groupID)
		try FileManager.default.createDirectory(
			at: existingGroup,
			withIntermediateDirectories: true
		)
		let valid = existingGroup.appendingPathComponent("valid.txt")
		try Data("keep me".utf8).write(to: valid)
		let service = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: managed
		)

		let staged = try await service.prepare(
			FileCapturePreparationInput(
				snapshot: FileTestFixtures.snapshot(files: [file]),
				mode: .storeCopies,
				groupID: groupID
			)
		)
		#expect(
			FileManager.default.fileExists(
				atPath: managed.stagingURL(for: groupID).path
			)
		)
		do {
			_ = try await service.finalize(staged)
			Issue.record("Expected finalization collision to fail")
		} catch {}
		#expect(try Data(contentsOf: valid) == Data("keep me".utf8))
		#expect(
			!FileManager.default.fileExists(
				atPath: managed.stagingURL(for: groupID).path
			)
		)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: managed.rootURL.path
			)
				== [groupID.uuidString]
		)
	}

	@Test
	func failedCanonicalSaveDeletesOnlyCommittedCaptureAndPreservesValidFiles()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let firstFile = try FileTestFixtures.writeFile(
			"first.txt",
			in: root,
			bytes: Data("first bytes".utf8)
		)
		let secondFile = try FileTestFixtures.writeFile(
			"second.txt",
			in: root,
			bytes: Data("second bytes".utf8)
		)
		let store = try makeStore()
		let harness = try FileCaptureHarness(
			storageMode: .storeCopies,
			store: store
		)
		let firstID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [firstFile])
			))?.registerID
		)
		let firstRegister = try #require(try store.register(id: firstID))
		let firstMetadata = try #require(firstRegister.localMetadata)
		guard
			case .managedCopy(let firstRelativePath) = firstMetadata.files[0]
				.kind
		else {
			Issue.record("Expected managed copy")
			return
		}
		let firstURL = harness.managedStore.url(
			forRelativePath: firstRelativePath
		)
		#expect(try Data(contentsOf: firstURL) == Data("first bytes".utf8))
		#expect(harness.managedChildren.count == 1)

		store.injectedSaveFailure = FilePreparationInjectedError.failed
		let failed = await harness.copySnapshot(
			FileTestFixtures.snapshot(files: [secondFile]),
			at: base.addingTimeInterval(1)
		)
		#expect(failed == .skipped(.storageFailed))
		#expect(try store.registers().map(\.id) == [firstID])
		#expect(try Data(contentsOf: firstURL) == Data("first bytes".utf8))
		#expect(harness.managedChildren.count == 1)
		#expect(
			harness.managedChildren[0].lastPathComponent
				== firstRelativePath.split(separator: "/").first.map(
					String.init
				)
		)
	}

	@Test func failingFinalizeSeamStillCleansStagedFiles() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		let service = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: managed
		)
		let store = try makeStore()
		let processor = makeProcessor(
			store: store,
			service: service,
			mode: .storeCopies,
			filePreparation: FailingFinalizeFilePreparation(base: service)
		)
		let outcome = try await processor.process(
			snapshot: FileTestFixtures.snapshot(files: [file]),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(outcome == .skipped(.storageFailed))
		#expect(try store.registers().isEmpty)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: managed.rootURL.path
			).isEmpty
		)
	}
}
