import Foundation
import SwiftData
import Testing

@testable import Put

struct OverlayLazyLoadingTests {
	func summary(_ id: UUID) -> RegisterSummary {
		RegisterSummary(id: id)
	}

	func loadedRegister(
		id: UUID,
		text: String,
		missingReferences: [MissingFileReference] = []
	) -> LoadedRegister {
		let snapshot = RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: Date(timeIntervalSince1970: 100),
			entryTime: Date(timeIntervalSince1970: 100),
			updatedAt: Date(timeIntervalSince1970: 100)
		)
		return RegisterCardPresentationBuilder.make(
			register: snapshot,
			missingReferences: missingReferences
		)
	}

	func complexRegister(id: UUID) throws -> RegisterSnapshot {
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data([1, 2, 3])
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
					type: "com.example.extra",
					data: Data([4, 5])
				),
			]),
		])
		let metadata = LocalRegisterMetadata(storageMode: .reference, files: [])
		return RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "first\nsecond",
			sourceAppBundleID: "com.example.app",
			sourceAppName: "Example",
			snapshotPayload: try JSONEncoder().encode(snapshot),
			localPayload: Data([9, 8, 7]),
			localMetadataPayload: try JSONEncoder().encode(metadata),
			isSyncEligible: false,
			captureTime: Date(timeIntervalSince1970: 100),
			entryTime: Date(timeIntervalSince1970: 100),
			updatedAt: Date(timeIntervalSince1970: 100)
		)
	}

	@Test func preparesVisibleViewportRegistersWithBoundedOverscan()
		async throws
	{
		let ids = (0..<5).map { _ in UUID() }
		let summaries = ids.map(summary)
		let texts = ["A", "B", "C", "D", "E"]
		var keyed: [UUID: LoadedRegister] = [:]
		for (index, id) in ids.enumerated() {
			keyed[id] = loadedRegister(id: id, text: texts[index])
		}
		let loader = FakeRegisterLoader(active: summaries, loaded: keyed)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.visibleRegisterSummaries.map(\.id) == ids)
		#expect(overlay.selectedRegisterID == ids[0])
		#expect(await loader.summaryRequests.count == 1)
		#expect(await loader.summaryRequests.first?.query == "")
		#expect(await loader.batchRequests.isEmpty)
		#expect(overlay.loadedRegister(for: ids[0]) == nil)

		await overlay.setVisibleRange(0..<2)
		#expect(overlay.visibleRegisterIndexRange == 0..<2)
		#expect(overlay.preparedRegisterIndexRange == 0..<3)
		#expect(overlay.loadedRegister(for: ids[0])?.snapshot.text == "A")
		#expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
		#expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
		#expect(
			overlay.loadedRegister(for: ids[0])?.presentation.metadata.kindLabel
				== "Text"
		)
		#expect(
			overlay.loadedRegister(for: ids[1])?.presentation.metadata
				.footerText == "1 characters"
		)
		#expect(overlay.loadedRegister(for: ids[3]) == nil)
		#expect(await loader.batchRequests.last == [ids[0], ids[1], ids[2]])
		#expect(await loader.presentationBuilds == 3)

		await overlay.setVisibleRange(2..<4)
		#expect(overlay.visibleRegisterIndexRange == 2..<4)
		#expect(overlay.preparedRegisterIndexRange == 1..<5)
		#expect(overlay.loadedRegister(for: ids[0]) == nil)
		#expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
		#expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
		#expect(overlay.loadedRegister(for: ids[3])?.snapshot.text == "D")
		#expect(overlay.loadedRegister(for: ids[4])?.snapshot.text == "E")
		#expect(await loader.batchRequests.last == [ids[3], ids[4]])
		#expect(await loader.presentationBuilds == 5)

		await overlay.setVisibleRange(1..<3)
		#expect(overlay.visibleRegisterIndexRange == 1..<3)
		#expect(overlay.preparedRegisterIndexRange == 0..<4)
		#expect(overlay.loadedRegister(for: ids[1])?.snapshot.text == "B")
		#expect(overlay.loadedRegister(for: ids[2])?.snapshot.text == "C")
		#expect(overlay.loadedRegister(for: ids[0])?.snapshot.text == "A")
		#expect(overlay.loadedRegister(for: ids[3])?.snapshot.text == "D")
		#expect(overlay.loadedRegister(for: ids[4]) == nil)
		#expect(await loader.batchRequests.last == [ids[0]])
		#expect(await loader.presentationBuilds == 6)
		#expect(await loader.singleSnapshotRequests.isEmpty)
	}
}
