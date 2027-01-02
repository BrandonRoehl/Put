import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func overlappingRelinksCannotSaveStaleMetadataOverNewerRelink()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root,
			bytes: Data("original".utf8)
		)
		let (harness, registerID, original) = try await captureRegister(
			storageMode: .storeCopies,
			files: [originalFile]
		)
		let originalRelative = try #require(
			managedRelativePath(original.localMetadata?.files[0])
		)
		let originalGroup = managedGroupName(originalRelative)
		let replacementA = try FileTestFixtures.writeFile(
			"replacement-a.txt",
			in: root,
			bytes: Data("A".utf8)
		)
		let replacementBData = Data("BBBB".utf8)
		let replacementB = try FileTestFixtures.writeFile(
			"replacement-b.txt",
			in: root,
			bytes: replacementBData
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		let witness = RelinkPreparationWitness()
		witness.setGate(true)
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: witness
		)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

		let olderTask = Task { @MainActor in
			try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacementA,
				in: spy
			)
		}
		await witness.waitForRequest(0)
		let newerTask = Task { @MainActor in
			try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacementB,
				in: spy
			)
		}
		await witness.waitForRequest(1)

		witness.release(1)
		let newerUpdated = try await newerTask.value
		witness.release(0)
		do {
			_ = try await olderTask.value
			Issue.record("Expected older relink to be rejected as stale")
		} catch is CancellationError {
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let metadata = try #require(newerUpdated.localMetadata)
		#expect(metadata.files[0].displayName == "replacement-b.txt")
		#expect(metadata.files[0].managedByteCount == replacementBData.count)
		let newerRelative = try #require(managedRelativePath(metadata.files[0]))
		let newerGroup = managedGroupName(newerRelative)
		#expect(newerGroup != originalGroup)
		let newerURL = harness.managedStore.url(forRelativePath: newerRelative)
		#expect(try Data(contentsOf: newerURL) == replacementBData)
		#expect(
			try rootChildren(at: harness.managedStore.rootURL)
				== [originalGroup, newerGroup]
		)
		#expect(try spy.base.register(id: registerID) == newerUpdated)
		#expect(
			try StorageFixtures.persistedRegisters(of: spy.base) == [
				newerUpdated
			]
		)
		#expect(spy.savedRegisters == [newerUpdated])
		#expect(spy.saveMainThreadFlags == [true])
		#expect(
			witness.inputs.map(\.replacementURL) == [
				replacementA, replacementB,
			]
		)
		let events = witness.recorded
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
		#expect(managed.recorded.allSatisfy { !$0.isMainThread })
	}
}
