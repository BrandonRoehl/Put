import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func storeCopiesStagesCopiesCountsBytesAndFinalizesOffMainActor()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let folder = root.appendingPathComponent("Folder", isDirectory: true)
		try FileManager.default.createDirectory(
			at: folder,
			withIntermediateDirectories: true
		)
		let nested = Data(repeating: 4, count: 300)
		try FileTestFixtures.writeFile(
			"deep/nested.bin",
			in: folder,
			bytes: nested
		)
		let nestedTwo = Data(repeating: 2, count: 40)
		try FileTestFixtures.writeFile(
			"other.bin",
			in: folder,
			bytes: nestedTwo
		)
		let fileBytes = Data(repeating: 7, count: 120)
		let file = try FileTestFixtures.writeFile(
			"doc.txt",
			in: root,
			bytes: fileBytes
		)
		let snapshot = FileTestFixtures.snapshot(files: [folder, file])

		let bookmarks = FakeBookmarkProvider()
		let managed = RecordingManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		let service = LocalFileReferenceService(
			bookmarks: bookmarks,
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
			snapshot: snapshot,
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		let registerID = try #require(outcome.registerID)
		let register = try #require(try store.register(id: registerID))
		let metadata = try #require(register.localMetadata)
		#expect(metadata.storageMode == .storeCopies)
		#expect(metadata.files.map(\.displayName) == ["Folder", "doc.txt"])
		#expect(metadata.files.map(\.itemIndex) == [0, 1])
		#expect(metadata.files.map(\.representationIndex) == [0, 0])
		#expect(metadata.files.map(\.elementIndex) == [0, 0])
		#expect(metadata.managedByteCount == 300 + 40 + 120)
		#expect(bookmarks.creationMainThreadFlags.isEmpty)
		#expect(!register.isSyncEligible)

		let observations = managed.recorded
		let operations = observations.map(\.operation)
		#expect(operations.filter { $0 == .makeStaging }.count == 1)
		#expect(
			operations.filter { if case .copy = $0 { true } else { false } }
				.count == 2
		)
		#expect(
			operations.filter {
				if case .byteCount = $0 { true } else { false }
			}.count == 2
		)
		#expect(operations.filter { $0 == .commit }.count == 1)
		#expect(observations.allSatisfy { !$0.isMainThread })
		#expect(observations.filter { $0.operation == .commit }.count == 1)

		let managedChildren = try FileManager.default.contentsOfDirectory(
			at: managed.rootURL,
			includingPropertiesForKeys: nil
		)
		#expect(managedChildren.count == 1)
		#expect(!managedChildren[0].lastPathComponent.hasPrefix(".staging-"))
		for fileMetadata in metadata.files {
			guard case .managedCopy(let relativePath) = fileMetadata.kind else {
				Issue.record("Expected managed copy")
				continue
			}
			let url = managed.url(forRelativePath: relativePath)
			#expect(FileManager.default.fileExists(atPath: url.path))
		}
		let savedFolder = managed.url(
			forRelativePath: {
				guard
					case .managedCopy(let relativePath) = metadata.files[0].kind
				else {
					return ""
				}
				return relativePath
			}()
		)
		#expect(
			try Data(
				contentsOf: savedFolder.appendingPathComponent(
					"deep/nested.bin"
				)
			) == nested
		)
		#expect(
			try Data(
				contentsOf: savedFolder.appendingPathComponent("other.bin")
			) == nestedTwo
		)
		let savedFile = managed.url(
			forRelativePath: {
				guard
					case .managedCopy(let relativePath) = metadata.files[1].kind
				else {
					return ""
				}
				return relativePath
			}()
		)
		#expect(try Data(contentsOf: savedFile) == fileBytes)

		let events = witness.recorded
		#expect(events.contains { $0.phase == .prepare })
		#expect(events.contains { $0.phase == .finalize })
		#expect(events.allSatisfy { !$0.isMainActor })
		#expect(witness.inputs.map(\.mode) == [.storeCopies])
	}
}
