import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func managedRelinkStagesCopiesCountsAndPreservesSiblingMetadata()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let fileA = try FileTestFixtures.writeFile(
			"a.txt",
			in: root,
			bytes: Data("A".utf8)
		)
		let fileB = try FileTestFixtures.writeFile(
			"b.txt",
			in: root,
			bytes: Data("BB".utf8)
		)
		let (harness, registerID, original) = try await captureRegister(
			storageMode: .storeCopies,
			files: [fileA, fileB]
		)
		let originalMetadata = try #require(original.localMetadata)
		let originalARelative = try #require(
			managedRelativePath(originalMetadata.files[0])
		)
		let originalBRelative = try #require(
			managedRelativePath(originalMetadata.files[1])
		)
		let originalBURL = harness.managedStore.url(
			forRelativePath: originalBRelative
		)
		let originalBData = try Data(contentsOf: originalBURL)
		let originalGroupName = managedGroupName(originalARelative)
		#expect(managedGroupName(originalBRelative) == originalGroupName)
		try FileManager.default.removeItem(
			at: harness.managedStore.url(forRelativePath: originalARelative)
		)

		let replacementData = Data("replacement bytes!".utf8)
		let replacement = try FileTestFixtures.writeFile(
			"new-a.txt",
			in: root,
			bytes: replacementData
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

		let updated = try await service.relink(
			registerID: registerID,
			referenceIndex: 0,
			to: replacement,
			in: spy
		)
		let metadata = try #require(updated.localMetadata)
		#expect(metadata.storageMode == .storeCopies)
		#expect(metadata.files.map(\.displayName) == ["new-a.txt", "b.txt"])
		#expect(
			metadata.files.map(\.originalPath) == [
				replacement.path, fileB.path,
			]
		)
		#expect(metadata.files[1] == originalMetadata.files[1])
		#expect(metadata.files[0].managedByteCount == replacementData.count)
		#expect(metadata.files[1].managedByteCount == originalBData.count)
		#expect(
			metadata.managedByteCount == replacementData.count
				+ originalBData.count
		)
		let newRelative = try #require(managedRelativePath(metadata.files[0]))
		let newGroupName = managedGroupName(newRelative)
		#expect(newGroupName != originalGroupName)
		let newManagedURL = harness.managedStore.url(
			forRelativePath: newRelative
		)
		#expect(try Data(contentsOf: newManagedURL) == replacementData)
		#expect(FileManager.default.fileExists(atPath: originalBURL.path))
		#expect(try Data(contentsOf: originalBURL) == originalBData)
		#expect(
			try rootChildren(at: harness.managedStore.rootURL)
				== [originalGroupName, newGroupName]
		)

		let operations = managed.operations
		#expect(operations.filter { $0 == .makeStaging }.count == 1)
		#expect(
			operations.filter { if case .copy = $0 { true } else { false } }
				.count == 1
		)
		#expect(
			operations.filter {
				if case .byteCount = $0 { true } else { false }
			}.count == 1
		)
		#expect(operations.filter { $0 == .commit }.count == 1)
		#expect(managed.recorded.allSatisfy { !$0.isMainThread })

		let events = witness.recorded
		#expect(events.contains { $0.phase == .prepareRelink })
		#expect(events.contains { $0.phase == .finalize })
		#expect(!events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })

		let plan = try #require(
			await CommitPlanner.plan(for: updated, fileReferences: service)
		)
		let restoredURLs = plan.pasteboardSnapshot.items.compactMap(
			\.firstFileURL
		)
		#expect(restoredURLs == [newManagedURL, originalBURL])
		#expect(updated.text == "\(replacement.path)\n\(fileB.path)")
		#expect(updated.searchableText.contains("new-a.txt"))
		#expect(updated.searchableText.contains("b.txt"))
		#expect(updated.captureTime == original.captureTime)
		#expect(updated.entryTime == original.entryTime)
		#expect(updated.updatedAt != original.updatedAt)
		#expect(
			updated.persistedByteCount
				== RegisterByteAccounting.persistedBytes(for: updated)
		)
		#expect(try spy.base.register(id: registerID) == updated)
		#expect(spy.savedRegisters == [updated])
		#expect(spy.saveMainThreadFlags == [true])
	}
}
