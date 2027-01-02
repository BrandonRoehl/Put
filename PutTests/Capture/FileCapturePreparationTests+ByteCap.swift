import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func overCapDiscardsStagedCopiesOffMainActorWithNoOrphans()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let folder = root.appendingPathComponent("BigFolder", isDirectory: true)
		try FileManager.default.createDirectory(
			at: folder,
			withIntermediateDirectories: true
		)
		try FileTestFixtures.writeFile(
			"nested/payload.bin",
			in: folder,
			bytes: Data(repeating: 9, count: 5_000)
		)
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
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
			byteCap: 2_048,
			filePreparation: ExecutorWitnessFilePreparation(
				base: service,
				witness: witness
			)
		)
		let outcome = try await processor.process(
			snapshot: FileTestFixtures.snapshot(files: [folder]),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(outcome == .skipped(.tooLarge))
		#expect(try store.registers().isEmpty)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: managed.rootURL.path
			).isEmpty
		)
		let operations = managed.recorded.map(\.operation)
		#expect(!operations.contains(.commit))
		#expect(
			operations.contains {
				if case .byteCount = $0 { true } else { false }
			}
		)
		let events = witness.recorded
		#expect(events.contains { $0.phase == .prepare })
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .finalize })
		#expect(events.allSatisfy { !$0.isMainActor })
	}

	@Test
	func referenceModeCapIgnoresTargetFileContentsAndStoreCopiesUsesMetadata()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let big = Data(repeating: 5, count: 100_000)
		let file = try FileTestFixtures.writeFile(
			"large.bin",
			in: root,
			bytes: big
		)
		let store = try makeStore()
		let referenceService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: ManagedFileStore(
				rootURL: root.appendingPathComponent("ref-managed")
			)
		)
		let referenceProcessor = makeProcessor(
			store: store,
			service: referenceService,
			mode: .reference,
			byteCap: 4_096
		)
		let outcome = try await referenceProcessor.process(
			snapshot: FileTestFixtures.snapshot(files: [file]),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		let registerID = try #require(outcome.registerID)
		let register = try #require(try store.register(id: registerID))
		#expect(register.localMetadata?.managedByteCount == 0)
		#expect(register.localMetadata?.storageMode == .reference)
		#expect(RegisterByteAccounting.persistedBytes(for: register) <= 4_096)

		let copiesService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: ManagedFileStore(
				rootURL: root.appendingPathComponent("copies-managed")
			)
		)
		let copiesStore = try makeStore()
		let copiesProcessor = makeProcessor(
			store: copiesStore,
			service: copiesService,
			mode: .storeCopies,
			byteCap: 4_096
		)
		let copiesOutcome = try await copiesProcessor.process(
			snapshot: FileTestFixtures.snapshot(files: [file]),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(copiesOutcome == .skipped(.tooLarge))
	}
}
