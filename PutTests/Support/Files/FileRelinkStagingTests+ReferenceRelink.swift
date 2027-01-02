import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	@Test func referenceRelinkStagesBookmarkOffMainActorAndPreservesMetadata()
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
			storageMode: .reference,
			files: [fileA, fileB]
		)
		let originalMetadata = try #require(original.localMetadata)
		let bookmarkCreationsAfterCapture = harness.bookmarks
			.creationMainThreadFlags.count
		try FileManager.default.removeItem(at: fileA)

		let replacement = try FileTestFixtures.writeFile(
			"replacement.txt",
			in: root,
			bytes: Data("replacement bytes".utf8)
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: root.appendingPathComponent(
				"relink-managed",
				isDirectory: true
			)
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
		#expect(metadata.storageMode == .reference)
		#expect(
			metadata.files.map(\.displayName) == ["replacement.txt", "b.txt"]
		)
		#expect(
			metadata.files.map(\.originalPath) == [
				replacement.path, fileB.path,
			]
		)
		#expect(metadata.files[1] == originalMetadata.files[1])
		#expect(metadata.files[0].managedByteCount == 0)
		guard
			case .securityScopedBookmark(let bookmark) = metadata.files[0].kind
		else {
			Issue.record("Expected relinked bookmark reference")
			return
		}
		#expect(harness.bookmarks.url(forBookmark: bookmark) == replacement)

		#expect(harness.bookmarks.createdURLs.last == replacement)
		#expect(
			harness.bookmarks.creationMainThreadFlags.count
				== bookmarkCreationsAfterCapture + 1
		)
		#expect(harness.bookmarks.creationMainThreadFlags.suffix(1) == [false])
		#expect(managed.recorded.isEmpty)

		let events = witness.recorded
		#expect(
			events.contains {
				$0.phase == .prepareRelink && $0.boundary == .entry
			}
		)
		#expect(
			events.contains {
				$0.phase == .prepareRelink && $0.boundary == .exit
			}
		)
		#expect(
			events.contains { $0.phase == .finalize && $0.boundary == .entry }
		)
		#expect(
			events.contains { $0.phase == .finalize && $0.boundary == .exit }
		)
		#expect(!events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
		#expect(witness.inputs.map(\.register) == [original])
		#expect(witness.inputs.map(\.referenceIndex) == [0])
		#expect(witness.inputs.map(\.replacementURL) == [replacement])

		let plan = try #require(
			await CommitPlanner.plan(for: updated, fileReferences: service)
		)
		#expect(
			plan.pasteboardSnapshot.items.compactMap(\.firstFileURL)
				== [replacement, fileB]
		)
		#expect(updated.text == "\(replacement.path)\n\(fileB.path)")
		#expect(updated.searchableText.contains("replacement.txt"))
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
		#expect(!spy.registerReadMainThreadFlags.isEmpty)
		#expect(spy.registerReadMainThreadFlags.allSatisfy { $0 })
	}

	@Test func referenceRelinkBookmarkFailurePreservesOriginal() async throws {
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
		harness.bookmarks.failCreation = true
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(harness: harness, witness: witness)
		let spy = RelinkPutStoreSpy(base: harness.store as! SwiftDataPutStore)

		do {
			_ = try await service.relink(
				registerID: registerID,
				referenceIndex: 0,
				to: replacement,
				in: spy
			)
			Issue.record("Expected bookmark failure")
		} catch let error as FileReferenceError {
			#expect(error == .storageFailed)
		} catch {
			Issue.record("Unexpected error: \(error)")
		}

		#expect(harness.bookmarks.creationMainThreadFlags.last == false)
		#expect(try spy.base.register(id: registerID) == original)
		#expect(spy.savedRegisters.isEmpty)
		#expect(witness.recorded.allSatisfy { !$0.isMainActor })
	}
}
