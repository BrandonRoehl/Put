import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test func referenceModePreservesExactFileMetadataOrderOffMainActor()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let (snapshot, urls) = try orderedSnapshot(in: root)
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
			mode: .reference,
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
		#expect(metadata.storageMode == .reference)
		#expect(
			metadata.files.map {
				[$0.itemIndex, $0.representationIndex, $0.elementIndex]
			}
				== [
					[0, 0, 0],
					[0, 2, 0],
					[0, 2, 1],
					[1, 0, 0],
					[1, 1, 0],
				]
		)
		#expect(
			metadata.files.map(\.displayName) == urls.map(\.lastPathComponent)
		)
		#expect(metadata.files.map(\.originalPath) == urls.map(\.path))
		#expect(metadata.files.allSatisfy { $0.managedByteCount == 0 })
		#expect(bookmarks.createdURLs == urls)
		#expect(
			bookmarks.creationMainThreadFlags
				== Array(repeating: false, count: 5)
		)
		#expect(bookmarks.accessStarts.isEmpty)
		#expect(bookmarks.accessStops.isEmpty)
		#expect(!register.isSyncEligible)
		#expect(try store.projectionSnapshot().registers.isEmpty)
		#expect(managed.recorded.isEmpty)

		let events = witness.recorded
		#expect(
			events.contains { $0.phase == .prepare && $0.boundary == .entry }
		)
		#expect(
			events.contains { $0.phase == .prepare && $0.boundary == .exit }
		)
		#expect(
			events.contains { $0.phase == .finalize && $0.boundary == .entry }
		)
		#expect(events.allSatisfy { !$0.isMainActor })
		#expect(witness.inputs.map(\.snapshot) == [snapshot])
		#expect(witness.inputs.map(\.mode) == [.reference])
	}
}
