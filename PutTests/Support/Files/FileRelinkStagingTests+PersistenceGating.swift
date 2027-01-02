import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test
	func relinkCancelledAfterPersistencePreparationDiscardsStagedCopy()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root,
			bytes: Data("original".utf8)
		)
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root,
			bytes: Data("replacement".utf8)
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
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		let fileWitness = RelinkPreparationWitness()
		let persistenceWitness = RegisterPersistencePreparationWitness()
		persistenceWitness.install(RegisterPersistencePreparer())
		persistenceWitness.setCancelAfterPrepare(true)
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: fileWitness,
			persistencePreparation: persistenceWitness
		)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

		let task = Task { @MainActor in
			try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
		}
		do {
			_ = try await task.value
			Issue.record("Expected cancellation after persistence preparation")
		} catch is CancellationError {
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let operations = managed.operations
		#expect(operations.contains(.makeStaging))
		#expect(!operations.contains(.commit))
		#expect(
			operations.contains { if case .delete = $0 { true } else { false } }
		)
		#expect(managed.recorded.allSatisfy { !$0.isMainThread })
		#expect(
			try rootChildren(at: harness.managedStore.rootURL) == [
				originalGroup
			]
		)
		#expect(try Data(contentsOf: originalURL) == originalData)
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
		#expect(fileWitness.recorded.contains { $0.phase == .discardStaged })
		#expect(!fileWitness.recorded.contains { $0.phase == .finalize })
		#expect(persistenceWitness.entryCount == 1)
		#expect(persistenceWitness.enteredOnMainActor == [false])
		#expect(persistenceWitness.exitedOnMainActor == [false])
	}

	@Test
	func overlappingRelinkRejectsStaleWorkAfterPersistencePreparation()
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
		let fileWitness = RelinkPreparationWitness()
		let persistenceWitness = RegisterPersistencePreparationWitness()
		persistenceWitness.install(RegisterPersistencePreparer())
		persistenceWitness.setGate(true)
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: fileWitness,
			persistencePreparation: persistenceWitness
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
		await persistenceWitness.waitForRequest(0)
		let newerTask = Task { @MainActor in
			try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacementB,
				in: spy
			)
		}
		await persistenceWitness.waitForRequest(1)
		persistenceWitness.release(1)
		let newerUpdated = try await newerTask.value
		persistenceWitness.release(0)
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
		#expect(spy.savedRegisters == [newerUpdated])
		#expect(managed.operations.filter { $0 == .commit }.count == 1)
		let events = fileWitness.recorded
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
		#expect(persistenceWitness.entryCount == 2)
		#expect(persistenceWitness.enteredOnMainActor.allSatisfy { !$0 })
		#expect(persistenceWitness.exitedOnMainActor.allSatisfy { !$0 })
		#expect(
			persistenceWitness.inputs.map(\.register.id)
				== [registerID, registerID]
		)
		#expect(try harness.store.register(id: registerID) == newerUpdated)
		#expect(try harness.store.register(id: registerID) != original)
	}
}
