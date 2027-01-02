import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func relinkMissingSourceFailsWithoutArtifactsOrSave() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root
		)
		let missing = root.appendingPathComponent("missing.txt")

		let (referenceHarness, referenceID, referenceOriginal) =
			try await captureRegister(
				storageMode: .reference,
				files: [originalFile]
			)
		let referenceBookmarkCount = referenceHarness.bookmarks
			.creationMainThreadFlags.count
		let referenceWitness = RelinkPreparationWitness()
		let referenceService = makeRelinkService(
			harness: referenceHarness,
			witness: referenceWitness
		)
		do {
			_ = try await referenceService.relink(
				registerID: referenceID,
				referenceIndex: 0,
				to: missing,
				in: referenceHarness.store
			)
			Issue.record("Expected missing source failure")
		} catch let error as FileReferenceError {
			#expect(error == .missingSource)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}
		#expect(
			referenceHarness.bookmarks.creationMainThreadFlags.count
				== referenceBookmarkCount
		)
		#expect(
			try referenceHarness.store.register(id: referenceID)
				== referenceOriginal
		)
		#expect(referenceWitness.recorded.allSatisfy { !$0.isMainActor })

		let (managedHarness, managedID, managedOriginal) =
			try await captureRegister(
				storageMode: .storeCopies,
				files: [originalFile]
			)
		let originalRelative = try #require(
			managedRelativePath(managedOriginal.localMetadata?.files[0])
		)
		let originalGroup = managedGroupName(originalRelative)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: managedHarness.managedStore.rootURL
		)
		let managedWitness = RelinkPreparationWitness()
		let managedService = makeRelinkService(
			harness: managedHarness,
			managed: managed,
			witness: managedWitness
		)
		do {
			_ = try await managedService.relink(
				registerID: managedID,
				referenceIndex: 0,
				to: missing,
				in: managedHarness.store
			)
			Issue.record("Expected missing source failure")
		} catch let error as FileReferenceError {
			#expect(error == .missingSource)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}
		#expect(managed.recorded.isEmpty)
		#expect(
			try rootChildren(at: managedHarness.managedStore.rootURL) == [
				originalGroup
			]
		)
		#expect(
			try managedHarness.store.register(id: managedID) == managedOriginal
		)
		#expect(managedWitness.recorded.allSatisfy { !$0.isMainActor })
	}

	@Test func overCapRelinkDiscardsStagedCopyAndPreservesOriginal()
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
		let originalURL = harness.managedStore.url(
			forRelativePath: originalRelative
		)
		let originalData = try Data(contentsOf: originalURL)
		let replacement = try FileTestFixtures.writeFile(
			"large-replacement.bin",
			in: root,
			bytes: Data(repeating: 7, count: 1_000)
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: witness,
			byteCap: original.persistedByteCount + 10
		)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

		do {
			_ = try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
			Issue.record("Expected too-large failure")
		} catch let error as FileReferenceError {
			#expect(error == .tooLarge)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let operations = managed.operations
		#expect(operations.contains(.makeStaging))
		#expect(
			operations.contains { if case .copy = $0 { true } else { false } }
		)
		#expect(
			operations.contains {
				if case .byteCount = $0 { true } else { false }
			}
		)
		#expect(
			operations.contains { if case .delete = $0 { true } else { false } }
		)
		#expect(!operations.contains(.commit))
		#expect(managed.recorded.allSatisfy { !$0.isMainThread })
		#expect(
			try rootChildren(at: harness.managedStore.rootURL) == [
				originalGroup
			]
		)
		#expect(try Data(contentsOf: originalURL) == originalData)
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
		let events = witness.recorded
		#expect(!events.contains { $0.phase == .finalize })
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
	}
}
