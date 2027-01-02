import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func stagingFailureBeforeFirstFileLeavesNoArtifactsOrRegister()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("first.txt", in: root)
		let snapshot = FileTestFixtures.snapshot(files: [file])
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		managed.failMakeStaging = true
		let service = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: managed
		)
		let store = try makeStore()
		let processor = makeProcessor(
			store: store,
			service: service,
			mode: .storeCopies
		)

		let outcome = try await processor.process(
			snapshot: snapshot,
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(outcome == .skipped(.storageFailed))
		#expect(try store.registers().isEmpty)
		let firstOperations = managed.recorded.map(\.operation)
		#expect(firstOperations.first == .makeStaging)
		#expect(
			firstOperations.contains {
				if case .delete = $0 { true } else { false }
			}
		)
		#expect(
			FileManager.default.fileExists(atPath: managed.rootURL.path)
				== false
		)

		managed.failMakeStaging = false
		managed.failCopyIndex = 0
		let secondOutcome = try await processor.process(
			snapshot: snapshot,
			sourceApp: CaptureTestSupport.safari,
			at: base.addingTimeInterval(1)
		)
		#expect(secondOutcome == .skipped(.storageFailed))
		#expect(try store.registers().isEmpty)
		#expect(
			try FileManager.default.contentsOfDirectory(
				atPath: managed.rootURL.path
			).isEmpty
		)
	}

	@Test
	func
		stagingFailureBetweenFilesAndDuringByteCountingCleansEveryStagedArtifact()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let files = try (1...3).map {
			try FileTestFixtures.writeFile("file\($0).txt", in: root)
		}
		let snapshot = FileTestFixtures.snapshot(files: files)

		for failure in ["copy-between", "byte-count"] {
			let managed = RecordingManagedFileStore(
				rootURL: root.appendingPathComponent(
					"managed-\(failure)",
					isDirectory: true
				)
			)
			if failure == "copy-between" {
				managed.failCopyIndex = 1
			} else {
				managed.failByteCountIndex = 1
			}
			let service = LocalFileReferenceService(
				bookmarks: FakeBookmarkProvider(),
				managed: managed
			)
			let store = try makeStore()
			let processor = makeProcessor(
				store: store,
				service: service,
				mode: .storeCopies
			)
			let outcome = try await processor.process(
				snapshot: snapshot,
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
			let operations = managed.recorded.map(\.operation)
			#expect(operations.contains(.commit) == false)
			let stagingDeletes = operations.filter {
				if case .delete = $0 { true } else { false }
			}
			#expect(stagingDeletes.count >= 1)
		}
	}

	@Test func bookmarkFailureAfterEarlierFilesSkipsWithoutPartialMetadata()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let files = try (1...3).map {
			try FileTestFixtures.writeFile("file\($0).txt", in: root)
		}
		let bookmarks = FakeBookmarkProvider()
		bookmarks.failCreationOnIndex = 1
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		let service = LocalFileReferenceService(
			bookmarks: bookmarks,
			managed: managed
		)
		let store = try makeStore()
		let processor = makeProcessor(
			store: store,
			service: service,
			mode: .reference
		)
		let outcome = try await processor.process(
			snapshot: FileTestFixtures.snapshot(files: files),
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		#expect(outcome == .skipped(.storageFailed))
		#expect(try store.registers().isEmpty)
		#expect(bookmarks.creationMainThreadFlags == [false, false])
		#expect(managed.recorded.isEmpty)
	}
}
