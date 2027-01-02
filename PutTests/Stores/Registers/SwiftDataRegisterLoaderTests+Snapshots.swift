import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func loadingSnapshotsIsLimitedToRequestedIDsAndBuildsPresentation()
		async throws
	{
		let store = try makeStore()
		let first = try save(
			textRegister(
				"First",
				time: 3,
				sourceAppBundleID: "com.apple.finder"
			),
			in: store
		)
		let second = try save(textRegister("Second", time: 2), in: store)
		_ = try save(textRegister("Third", time: 1), in: store)

		let loader = SwiftDataRegisterLoader(container: store.container)
		let loaded = try await loader.loadRegisters(ids: [first.id, second.id])
		#expect(Set(loaded.map(\.snapshot.id)) == Set([first.id, second.id]))
		let firstLoaded = try #require(
			loaded.first { $0.snapshot.id == first.id }
		)
		#expect(firstLoaded.presentation.sourceAppIcon.image.size.width > 0)
		let secondLoaded = try #require(
			loaded.first { $0.snapshot.id == second.id }
		)
		#expect(secondLoaded.presentation.metadata.kindLabel == "Text")
		#expect(secondLoaded.presentation.metadata.footerText == "6 characters")
		#expect(secondLoaded.presentation.captureTimeText.isEmpty == false)

		let onDemand = try #require(
			try await loader.loadRegisters(ids: [first.id]).first
		)
		#expect(onDemand.snapshot.text == "First")
		#expect(onDemand.presentation.metadata.kindLabel == "Text")

		let snapshotOnly = try #require(
			try await loader.loadSnapshot(id: first.id)
		)
		#expect(snapshotOnly == first)
		#expect(try await loader.loadSnapshot(id: UUID()) == nil)
	}

	@Test func snapshotOnlyLoadPreservesCompleteLocalOnlyRegister() async throws
	{
		let store = try makeStore()
		let pasteboard = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data([1, 2, 3])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.png,
					data: Data([0x89, 0x50, 0x4E, 0x47])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("first".utf8)
				),
			]),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("second".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.rtf,
					data: Data("rtf".utf8)
				),
			]),
		])
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "doc.pdf",
					originalPath: "/tmp/doc.pdf",
					kind: .securityScopedBookmark(Data("bookmark".utf8))
				)
			]
		)
		let register = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .image,
			text: "first\nsecond",
			sourceAppBundleID: "com.example.app",
			sourceAppName: "Example",
			snapshotPayload: try JSONEncoder().encode(pasteboard),
			localPayload: Data([9, 8, 7]),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		let saved = try save(register, in: store)
		let loader = SwiftDataRegisterLoader(container: store.container)

		let loaded = try #require(try await loader.loadSnapshot(id: saved.id))
		#expect(loaded == saved)
		let restored = try #require(loaded.capturedSnapshot)
		#expect(restored == pasteboard)
		#expect(restored.items.map(\.representations.count) == [3, 2])
		#expect(restored.plainTextProjection == "first\nsecond")
		#expect(loaded.localPayload == Data([9, 8, 7]))
		#expect(loaded.localMetadata == metadata)
		#expect(loaded.localFileReferences.map(\.displayName) == ["doc.pdf"])
		#expect(!loaded.isSyncEligible)
	}

	@Test func snapshotCommitHealthRevalidatesReferencedFilesOnEveryCall()
		async throws
	{
		let store = try makeStore()
		let harness = try FileCaptureHarness(store: store)
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let outcome = try #require(
			await harness.copySnapshot(FileTestFixtures.snapshot(files: [file]))
		)
		let registerID = try #require(outcome.registerID)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: harness.fileReferences
		)
		let snapshot = try #require(
			try await loader.loadSnapshot(id: registerID)
		)
		#expect(snapshot.localFileReferences.count == 1)
		#expect(await loader.canCommit(snapshot))

		try FileManager.default.removeItem(at: file)
		#expect(!(await loader.canCommit(snapshot)))

		_ = try FileTestFixtures.writeFile("doc.txt", in: root)
		#expect(await loader.canCommit(snapshot))
	}

	@Test func missingReferencesAreComputedForLoadedSnapshots() async throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let harness = try FileCaptureHarness(store: store)
		let root = try FileTestFixtures.makeTempDirectory()
		let file = try FileTestFixtures.writeFile("doc.txt", in: root)
		let outcome = try #require(
			await harness.copySnapshot(FileTestFixtures.snapshot(files: [file]))
		)
		let registerID = try #require(outcome.registerID)
		try FileManager.default.removeItem(at: file)

		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: harness.fileReferences
		)
		let loaded = try await loader.loadRegisters(ids: [registerID])
		let register = try #require(loaded.first)
		#expect(
			register.presentation.missingReferences.map(\.displayName) == [
				"doc.txt"
			]
		)
		#expect(register.presentation.metadata.hasMissingReference)
	}
}
