import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func preCancelledRelinkHasNoSideEffects() async throws {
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
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root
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

		let task = Task { @MainActor in
			withUnsafeCurrentTask { $0?.cancel() }
			return try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
		}
		do {
			_ = try await task.value
			Issue.record("Expected cancellation")
		} catch is CancellationError {
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		#expect(managed.recorded.isEmpty)
		#expect(witness.recorded.isEmpty)
		#expect(
			try rootChildren(at: harness.managedStore.rootURL) == [
				originalGroup
			]
		)
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
	}

	@Test func cancellationAfterPrepareAndAfterFinalizeCleanNewArtifacts()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root
		)
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root,
			bytes: Data("replacement".utf8)
		)

		let (afterPrepareHarness, afterPrepareID, afterPrepareOriginal) =
			try await captureRegister(
				storageMode: .storeCopies,
				files: [originalFile]
			)
		let afterPrepareRelative = try #require(
			managedRelativePath(afterPrepareOriginal.localMetadata?.files[0])
		)
		let afterPrepareGroup = managedGroupName(afterPrepareRelative)
		let afterPrepareManaged = RelinkRecordingManagedFileStore(
			rootURL: afterPrepareHarness.managedStore.rootURL
		)
		let afterPrepareWitness = RelinkPreparationWitness()
		afterPrepareWitness.setCancelAfterPrepare(true)
		let afterPrepareService = makeRelinkService(
			harness: afterPrepareHarness,
			managed: afterPrepareManaged,
			witness: afterPrepareWitness
		)
		let afterPrepareSpy = RelinkPutStoreSpy(
			base: afterPrepareHarness.store as! SwiftDataPutStore
		)
		let afterPrepareTask = Task { @MainActor in
			try await afterPrepareService.relink(
				registerID: afterPrepareID,
				referenceIndex: 0,
				to: replacement,
				in: afterPrepareSpy
			)
		}
		do {
			_ = try await afterPrepareTask.value
			Issue.record("Expected cancellation after prepare")
		} catch is CancellationError {
		} catch {
			Issue.record("Unexpected error: \(error)")
		}
		let afterPrepareOperations = afterPrepareManaged.operations
		#expect(
			afterPrepareOperations.contains {
				if case .byteCount = $0 { true } else { false }
			}
		)
		#expect(!afterPrepareOperations.contains(.commit))
		#expect(
			afterPrepareOperations.contains {
				if case .delete = $0 { true } else { false }
			}
		)
		#expect(afterPrepareManaged.recorded.allSatisfy { !$0.isMainThread })
		#expect(
			try rootChildren(at: afterPrepareHarness.managedStore.rootURL)
				== [afterPrepareGroup]
		)
		#expect(
			try afterPrepareSpy.base.register(id: afterPrepareID)
				== afterPrepareOriginal
		)
		#expect(afterPrepareSpy.savedRegisters.isEmpty)
		let afterPrepareEvents = afterPrepareWitness.recorded
		#expect(afterPrepareEvents.contains { $0.phase == .discardStaged })
		#expect(!afterPrepareEvents.contains { $0.phase == .discardFinalized })
		#expect(afterPrepareEvents.allSatisfy { !$0.isMainActor })

		let (afterFinalizeHarness, afterFinalizeID, afterFinalizeOriginal) =
			try await captureRegister(
				storageMode: .storeCopies,
				files: [originalFile]
			)
		let afterFinalizeRelative = try #require(
			managedRelativePath(afterFinalizeOriginal.localMetadata?.files[0])
		)
		let afterFinalizeGroup = managedGroupName(afterFinalizeRelative)
		let afterFinalizeManaged = RelinkRecordingManagedFileStore(
			rootURL: afterFinalizeHarness.managedStore.rootURL
		)
		let afterFinalizeWitness = RelinkPreparationWitness()
		afterFinalizeWitness.setCancelAfterFinalize(true)
		let afterFinalizeService = makeRelinkService(
			harness: afterFinalizeHarness,
			managed: afterFinalizeManaged,
			witness: afterFinalizeWitness
		)
		let afterFinalizeSpy = RelinkPutStoreSpy(
			base: afterFinalizeHarness.store as! SwiftDataPutStore
		)
		let afterFinalizeTask = Task { @MainActor in
			try await afterFinalizeService.relink(
				registerID: afterFinalizeID,
				referenceIndex: 0,
				to: replacement,
				in: afterFinalizeSpy
			)
		}
		do {
			_ = try await afterFinalizeTask.value
			Issue.record("Expected cancellation after finalize")
		} catch is CancellationError {
		} catch {
			Issue.record("Unexpected error: \(error)")
		}
		let afterFinalizeOperations = afterFinalizeManaged.operations
		#expect(afterFinalizeOperations.contains(.commit))
		#expect(
			afterFinalizeOperations.contains {
				if case .delete = $0 { true } else { false }
			}
		)
		#expect(afterFinalizeManaged.recorded.allSatisfy { !$0.isMainThread })
		#expect(
			try rootChildren(at: afterFinalizeHarness.managedStore.rootURL)
				== [afterFinalizeGroup]
		)
		#expect(
			try afterFinalizeSpy.base.register(id: afterFinalizeID)
				== afterFinalizeOriginal
		)
		#expect(afterFinalizeSpy.savedRegisters.isEmpty)
		let afterFinalizeEvents = afterFinalizeWitness.recorded
		#expect(afterFinalizeEvents.contains { $0.phase == .discardFinalized })
		#expect(afterFinalizeEvents.allSatisfy { !$0.isMainActor })
	}
}
