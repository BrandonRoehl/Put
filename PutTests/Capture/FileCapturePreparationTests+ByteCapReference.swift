import Foundation
import Testing

@testable import Put

extension FileCapturePreparationTests {
	@Test
	func referenceCaptureFitsExactCapAndExcludesTargetFileContents()
		async throws
	{
		let root = try FileTestFixtures.makeTempDirectory()
		let targetBytes = Data(repeating: 5, count: 100_000)
		let file = try FileTestFixtures.writeFile(
			"reference-😀.bin",
			in: root,
			bytes: targetBytes
		)
		let snapshot = FileTestFixtures.snapshot(files: [file])
		let app = SourceApp(
			bundleID: "com.example.Reference",
			name: "Finder"
		)
		let search = "\(file.path)\n\(file.lastPathComponent)\nFinder"

		let probeStore = try makeStore()
		let probeService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: ManagedFileStore(
				rootURL: root.appendingPathComponent("probe-reference")
			)
		)
		let probe = try await makeProcessor(
			store: probeStore,
			service: probeService,
			mode: .reference
		).process(snapshot: snapshot, sourceApp: app, at: base)
		let probeID = try #require(probe.registerID)
		let probeRegister = try #require(try probeStore.register(id: probeID))
		#expect(probeRegister.searchableText == search)
		let expected = ByteCapTestSupport.totalBytes(
			for: probeRegister,
			searchableText: search
		)
		#expect(expected < targetBytes.count)

		let exactStore = try makeStore()
		let exactManaged = ManagedFileStore(
			rootURL: root.appendingPathComponent("exact-reference")
		)
		let exactService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: exactManaged,
			byteCap: expected
		)
		let exactOutcome = try await makeProcessor(
			store: exactStore,
			service: exactService,
			mode: .reference,
			byteCap: expected
		).process(snapshot: snapshot, sourceApp: app, at: base)
		let exactID = try #require(exactOutcome.registerID)
		let exactRegister = try #require(try exactStore.register(id: exactID))
		#expect(exactRegister.searchableText == search)
		#expect(
			ByteCapTestSupport.totalBytes(
				for: exactRegister,
				searchableText: search
			) == expected
		)
		#expect(
			RegisterByteAccounting.persistedBytes(for: exactRegister)
				== expected
		)
		#expect(
			try ByteCapTestSupport.managedEntries(at: exactManaged.rootURL)
				.isEmpty
		)

		let overStore = try makeStore()
		let old = ByteCapTestSupport.historyText(
			"old",
			at: base.addingTimeInterval(-2)
		)
		let newer = ByteCapTestSupport.historyText(
			"newer",
			at: base.addingTimeInterval(-1)
		)
		try overStore.saveRegister(old)
		try overStore.saveRegister(newer)
		try overStore.setSetting("1", forKey: HistoryCapacity.settingKey)
		let overManaged = ManagedFileStore(
			rootURL: root.appendingPathComponent("over-reference")
		)
		let overService = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: overManaged,
			byteCap: expected - 1
		)
		let overOutcome = try await makeProcessor(
			store: overStore,
			service: overService,
			mode: .reference,
			byteCap: expected - 1
		).process(snapshot: snapshot, sourceApp: app, at: base)
		#expect(overOutcome == .skipped(.tooLarge))
		#expect(
			try StorageFixtures.persistedRegisters(of: overStore).count == 2
		)
		#expect(try overStore.register(id: old.id) == old)
		#expect(try overStore.register(id: newer.id) == newer)
		#expect(
			try ByteCapTestSupport.managedEntries(at: overManaged.rootURL)
				.isEmpty
		)
	}
}
