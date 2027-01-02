import Foundation
import Testing

@testable import Put

struct FileCapturePreparationTests {
	let base = CaptureTestSupport.baseTime

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func makeProcessor(
		store: any PutStore,
		service: LocalFileReferenceService,
		mode: FileStorageMode,
		byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
		filePreparation: (any FileCapturePreparing)? = nil
	) -> RegisterCaptureProcessor {
		RegisterCaptureProcessor(
			store: store,
			rules: .standard,
			secureInput: FakeSecureInputProvider(),
			byteCap: byteCap,
			fileReferences: service,
			filePreparation: filePreparation,
			storageModeProvider: { mode }
		)
	}

	func orderedSnapshot(in root: URL) throws -> (
		PasteboardSnapshot, [URL]
	) {
		let a = try FileTestFixtures.writeFile(
			"a.txt",
			in: root,
			bytes: Data("a".utf8)
		)
		let b = try FileTestFixtures.writeFile(
			"b.txt",
			in: root,
			bytes: Data("bb".utf8)
		)
		let c = try FileTestFixtures.writeFile(
			"c.txt",
			in: root,
			bytes: Data("ccc".utf8)
		)
		let d = try FileTestFixtures.writeFile(
			"d.txt",
			in: root,
			bytes: Data("dddd".utf8)
		)
		let e = try FileTestFixtures.writeFile(
			"e.txt",
			in: root,
			bytes: Data("eeeee".utf8)
		)
		let legacy = try FileTestFixtures.legacyFilenamesItem(paths: [
			b.path, c.path,
		])
		.representations[0]
		let secondLegacy = try FileTestFixtures.legacyFilenamesItem(paths: [
			e.path
		])
		.representations[0]
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data(a.absoluteString.utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("ignored text".utf8)
				),
				legacy,
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data(d.absoluteString.utf8)
				),
				secondLegacy,
			]),
		])
		return (snapshot, [a, b, c, d, e])
	}

	@Test func metadataPreservesOrderInStoreCopiesMode() async throws {
		let root = try FileTestFixtures.makeTempDirectory()
		let (snapshot, urls) = try orderedSnapshot(in: root)
		let managed = ManagedFileStore(
			rootURL: root.appendingPathComponent("managed", isDirectory: true)
		)
		let service = LocalFileReferenceService(
			bookmarks: FakeBookmarkProvider(),
			managed: managed
		)
		let store = try makeStore()
		let processor = makeProcessor(
			store: store,
			service: service,
			mode: .storeCopies
		)

		let outcome = try await processor.process(
			snapshot: snapshot,
			sourceApp: CaptureTestSupport.safari,
			at: base
		)
		let registerID = try #require(outcome.registerID)
		let metadata = try #require(
			try store.register(id: registerID)?.localMetadata
		)
		#expect(
			metadata.files.map {
				[$0.itemIndex, $0.representationIndex, $0.elementIndex]
			}
				== [
					[0, 0, 0],
					[0, 2, 0],
					[0, 2, 1],
					[1, 0, 0],
					[1, 1, 0],
				]
		)
		#expect(
			metadata.files.map(\.displayName) == urls.map(\.lastPathComponent)
		)
		let expectedBytes = urls.map { (try? Data(contentsOf: $0).count) ?? 0 }
		#expect(metadata.files.map(\.managedByteCount) == expectedBytes)
		for (index, file) in metadata.files.enumerated() {
			guard case .managedCopy(let relativePath) = file.kind else {
				Issue.record("Expected managed copy")
				continue
			}
			#expect(
				relativePath.hasSuffix(
					"/\(index)/\(urls[index].lastPathComponent)"
				)
			)
			#expect(
				try Data(contentsOf: managed.url(forRelativePath: relativePath))
					== (try Data(contentsOf: urls[index]))
			)
		}
	}
}
