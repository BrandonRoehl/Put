import Foundation
import Testing

@testable import Put

extension FileRelinkStagingTests {
	private func captureFileRegister(
		file: URL,
		app: SourceApp,
		byteCap: Int = RegisterByteAccounting.maxPersistedBytes
	) async throws -> (
		harness: FileCaptureHarness,
		registerID: UUID,
		register: RegisterSnapshot
	) {
		let harness = try FileCaptureHarness(
			byteCap: byteCap,
			storageMode: .storeCopies
		)
		let registerID = try #require(
			(await harness.copySnapshot(
				FileTestFixtures.snapshot(files: [file]),
				app: app
			))?.registerID
		)
		let register = try #require(
			try harness.store.register(id: registerID)
		)
		return (harness, registerID, register)
	}

	@Test
	func relinkRecountsReplacedSnapshotAndNamesAtExactCap()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let originalFile = try FileTestFixtures.writeFile(
			"original.txt",
			in: root,
			bytes: Data("original".utf8)
		)
		let replacement = try FileTestFixtures.writeFile(
			"replacement-应用 😀.txt",
			in: root,
			bytes: Data("replacement bytes 😀".utf8)
		)
		let app = SourceApp(
			bundleID: "com.example.Relink",
			name: "Finder 应用"
		)
		let appName = try #require(app.name)
		let search =
			"\(replacement.path)\n\(replacement.lastPathComponent)\n\(appName)"

		let (probeHarness, probeID, probeOriginal) =
			try await captureFileRegister(
				file: originalFile,
				app: app
			)
		let probeService = makeRelinkService(harness: probeHarness)
		let probeUpdated = try await probeService.relink(
			registerID: probeID,
			referenceIndex: 0,
			to: replacement,
			in: probeHarness.store
		)
		#expect(probeUpdated.searchableText == search)
		let expected = ByteCapTestSupport.totalBytes(
			for: probeUpdated,
			searchableText: search
		)
		let probeInitialSearch =
			"\(originalFile.path)\n\(originalFile.lastPathComponent)\n\(appName)"
		let probeInitialBytes = ByteCapTestSupport.totalBytes(
			for: probeOriginal,
			searchableText: probeInitialSearch
		)
		#expect(probeInitialBytes < expected - 1)

		let (exactHarness, exactID, _) = try await captureFileRegister(
			file: originalFile,
			app: app,
			byteCap: expected
		)
		let exactService = makeRelinkService(
			harness: exactHarness,
			byteCap: expected
		)
		let updated = try await exactService.relink(
			registerID: exactID,
			referenceIndex: 0,
			to: replacement,
			in: exactHarness.store
		)
		#expect(updated.searchableText == search)
		#expect(
			ByteCapTestSupport.totalBytes(
				for: updated,
				searchableText: search
			) == expected
		)
		#expect(RegisterByteAccounting.persistedBytes(for: updated) == expected)
		let exactStore = try #require(
			exactHarness.store as? SwiftDataPutStore
		)
		#expect(
			try exactStore.fetchRegister(id: exactID)?.searchableText == search
		)
		#expect(exactHarness.managedChildren.count == 2)

		let overHarness = try FileCaptureHarness(
			byteCap: expected,
			storageMode: .storeCopies
		)
		let oldID = try #require(
			(await overHarness.copySnapshot(
				.plainText("older"),
				at: base.addingTimeInterval(-1),
				app: app
			))?.registerID
		)
		let capture = await overHarness.copySnapshot(
			FileTestFixtures.snapshot(files: [originalFile]),
			app: app
		)
		let registerID = try #require(capture?.registerID)
		let original = try #require(
			try overHarness.store.register(id: registerID)
		)
		let originalRelative = try #require(
			managedRelativePath(original.localMetadata?.files[0])
		)
		let originalGroup = managedGroupName(originalRelative)
		let originalURL = overHarness.managedStore.url(
			forRelativePath: originalRelative
		)
		let originalData = try Data(contentsOf: originalURL)
		try overHarness.store.setSetting(
			"1",
			forKey: HistoryCapacity.settingKey
		)
		let managed = RelinkRecordingManagedFileStore(
			rootURL: overHarness.managedStore.rootURL
		)
		let witness = RelinkPreparationWitness()
		let service = makeRelinkService(
			harness: overHarness,
			managed: managed,
			witness: witness,
			byteCap: expected - 1
		)
		let spy = RelinkPutStoreSpy(
			base: try #require(overHarness.store as? SwiftDataPutStore)
		)
		let originalModelSearch = try #require(
			try (overHarness.store as? SwiftDataPutStore)?.fetchRegister(
				id: registerID
			)?.searchableText
		)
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
		#expect(!operations.contains(.commit))
		#expect(
			operations.contains { if case .delete = $0 { true } else { false } }
		)
		#expect(managed.recorded.allSatisfy { !$0.isMainThread })
		#expect(
			try rootChildren(at: overHarness.managedStore.rootURL) == [
				originalGroup
			]
		)
		#expect(try Data(contentsOf: originalURL) == originalData)
		#expect(try spy.base.register(id: registerID) == original)
		#expect(try spy.base.register(id: oldID) != nil)
		#expect(try spy.base.registers().count == 2)
		#expect(spy.savedRegisters.isEmpty)
		#expect(
			try (overHarness.store as? SwiftDataPutStore)?.fetchRegister(
				id: registerID
			)?.searchableText == originalModelSearch
		)
		let events = witness.recorded
		#expect(events.contains { $0.phase == .discardStaged })
		#expect(!events.contains { $0.phase == .finalize })
		#expect(!events.contains { $0.phase == .discardFinalized })
		#expect(events.allSatisfy { !$0.isMainActor })
	}
}
