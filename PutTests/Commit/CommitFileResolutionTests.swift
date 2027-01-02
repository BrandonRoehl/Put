import Foundation
import Testing

@testable import Put

struct CommitFileResolutionTests {
	private let base = CaptureTestSupport.baseTime

	func trackedRegister(
		id: UUID = UUID(),
		originalURL: URL,
		bookmark: Data = Data([1, 2, 3])
	) throws -> RegisterSnapshot {
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data(originalURL.absoluteString.utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data(originalURL.lastPathComponent.utf8)
				),
			])
		])
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: originalURL.lastPathComponent,
					originalPath: originalURL.path,
					kind: .securityScopedBookmark(bookmark)
				)
			]
		)
		return RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .files,
			text: originalURL.path,
			snapshotPayload: try JSONEncoder().encode(snapshot),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
	}

	func mixedResolvedSnapshot(url: URL) -> PasteboardSnapshot {
		PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.fileURL,
					data: Data(url.absoluteString.utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("resolved.txt".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data([1, 2, 3])
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.other",
					data: Data([9, 8, 7])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("second item".utf8)
				),
			]),
		])
	}

	@Test func resolvedSnapshotRunsOffMainActorThroughSendableFileResolver()
		async throws
	{
		let originalURL = URL(fileURLWithPath: "/tmp/original.txt")
		let resolvedURL = URL(fileURLWithPath: "/tmp/resolved.txt")
		let register = try trackedRegister(originalURL: originalURL)
		let resolved = mixedResolvedSnapshot(url: resolvedURL)
		let resolver = requireSendable(FakeCommitFileResolver(result: resolved))

		let full = try #require(
			await CommitPlanner.plan(for: register, fileReferences: resolver)
		)
		#expect(resolver.requests == [register])
		#expect(resolver.enteredOnMainThread == [false])
		#expect(full.registerID == register.id)
		#expect(full.pasteboardSnapshot == resolved)
		#expect(full.pasteboardSnapshot.items.count == 2)
		#expect(full.pasteboardSnapshot.items[0].representations.count == 3)
		#expect(full.pasteboardSnapshot.items[1].representations.count == 2)
		#expect(!full.isPlainTextOnly)
		#expect(full.action == .copyOnly(.copyOnly))

		let plain = try #require(
			await CommitPlanner.plan(
				for: register,
				plainTextOnly: true,
				fileReferences: resolver
			)
		)
		#expect(resolver.requests.count == 2)
		#expect(resolver.enteredOnMainThread == [false, false])
		#expect(
			plain.pasteboardSnapshot
				== .plainText("/tmp/resolved.txt\nsecond item")
		)
		#expect(plain.isPlainTextOnly)

		#expect(
			await CommitPlanner.plan(for: register, fileReferences: nil) == nil
		)
	}

	func firstBookmark(in register: RegisterSnapshot) -> Data? {
		guard
			case .securityScopedBookmark(let data)? = register.localMetadata?
				.files.first?.kind
		else {
			return nil
		}
		return data
	}
}
