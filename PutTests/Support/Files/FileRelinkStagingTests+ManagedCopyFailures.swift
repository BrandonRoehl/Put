import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func managedRelinkCopyFailureCleansStagingAndPreservesOriginal()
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
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root,
			bytes: Data("replacement".utf8)
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		managed.failCopyIndex = 0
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
			Issue.record("Expected copy failure")
		} catch let error as FileReferenceError {
			#expect(error == .storageFailed)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		let operations = managed.operations
		#expect(operations.contains(.makeStaging))
		#expect(
			operations.contains { if case .copy = $0 { true } else { false } }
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
		#expect(try Data(contentsOf: originalURL) == Data("original".utf8))
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
		#expect(witness.recorded.allSatisfy { !$0.isMainActor })
	}

	@Test func managedRelinkByteCountFailureCleansStagingAndPreservesOriginal()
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
		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root,
			bytes: Data("replacement".utf8)
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: harness.managedStore.rootURL
		)
		managed.failByteCountIndex = 0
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
			Issue.record("Expected byte-count failure")
		} catch let error as FileReferenceError {
			#expect(error == .storageFailed)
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
		#expect(try Data(contentsOf: originalURL) == Data("original".utf8))
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
		#expect(witness.recorded.allSatisfy { !$0.isMainActor })
	}
}
