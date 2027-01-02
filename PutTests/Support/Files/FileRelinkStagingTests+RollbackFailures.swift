import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func managedRelinkFinalizeFailureCleansStagingAndPreservesOriginal()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root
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
			"replacement.txt",
			in: root
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		managed.failCommit = true
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: witness
		)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

		do {
			_ = try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
			Issue.record("Expected finalize failure")
		} catch let error as FileReferenceError {
			#expect(error == .storageFailed)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let operations = managed.operations
		#expect(operations.contains(.commit))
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
		let events = witness.recorded
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
	}

	@Test func managedRelinkSaveFailureRestoresPersistedStateAndDeletesNewCopy()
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
			"replacement.txt",
			in: root,
			bytes: Data("replacement".utf8)
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(
			harness: harness,
			managed: managed,
			witness: witness
		)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
		spy.base.injectedSaveFailure = RelinkTestError.saveFailed

		do {
			_ = try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
			Issue.record("Expected save failure")
		} catch let error as RelinkTestError {
			#expect(error == .saveFailed)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let operations = managed.operations
		#expect(operations.contains(.commit))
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
		#expect(
			try StorageFixtures.persistedRegisters(of: spy.base) == [original]
		)
		#expect(spy.savedRegisters.count == 1)
		#expect(spy.saveMainThreadFlags == [true])
		let events = witness.recorded
		#expect(events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
	}

	@Test func referenceRelinkSaveFailureRestoresPersistedState() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root
		)
		let (harness, registerID, original) = try await captureRegister(
			storageMode: .reference,
			files: [originalFile]
		)
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root
		)
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(harness: harness, witness: witness)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)
		spy.base.injectedSaveFailure = RelinkTestError.saveFailed

		do {
			_ = try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
			Issue.record("Expected save failure")
		} catch let error as RelinkTestError {
			#expect(error == .saveFailed)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		#expect(try spy.base.register(id: registerID) == original)
		#expect(
			try StorageFixtures.persistedRegisters(of: spy.base) == [original]
		)
		#expect(spy.savedRegisters.count == 1)
		#expect(spy.saveMainThreadFlags == [true])
		let events = witness.recorded
		#expect(events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
	}
}
