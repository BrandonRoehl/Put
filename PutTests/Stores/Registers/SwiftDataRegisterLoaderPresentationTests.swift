import AppKit
import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import Put

struct SwiftDataRegisterLoaderPresentationTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory
	let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func saveText(
		_ text: String,
		time: TimeInterval,
		sourceAppBundleID: String? = nil,
		sourceAppName: String? = nil,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		let snapshot = RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: text,
			sourceAppBundleID: sourceAppBundleID,
			sourceAppName: sourceAppName,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(snapshot)
		return snapshot
	}

	func waitUntil(_ condition: () -> Bool) async {
		for _ in 0..<10_000 {
			if condition() { return }
			await Task.yield()
		}
	}

	func expectSamePresentation(
		_ actual: LoadedRegister,
		_ expected: LoadedRegister
	) {
		#expect(actual.snapshot == expected.snapshot)
		#expect(actual.presentation.metadata == expected.presentation.metadata)
		#expect(
			actual.presentation.missingReferences
				== expected.presentation.missingReferences
		)
		#expect(
			actual.presentation.sourceAppTint
				== expected.presentation.sourceAppTint
		)
		#expect(
			actual.presentation.captureTimeText
				== expected.presentation.captureTimeText
		)
		#expect(
			actual.presentation.plainPreviewText
				== expected.presentation.plainPreviewText
		)
		#expect(
			actual.presentation.richText.map { String($0.characters) }
				== expected.presentation.richText.map { String($0.characters) }
		)
		#expect(
			(actual.presentation.image != nil)
				== (expected.presentation.image != nil)
		)
		#expect(
			actual.presentation.sourceAppIcon.image.size
				== expected.presentation.sourceAppIcon.image.size
		)
		#expect(
			actual.presentation.mixedItems.map(previewDescriptor)
				== expected.presentation.mixedItems.map(previewDescriptor)
		)
		#expect(
			actual.presentation.previewItems.map(previewDescriptor)
				== expected.presentation.previewItems.map(previewDescriptor)
		)
	}

	private func previewDescriptor(_ item: RegisterCardDecodedPreviewItem)
		-> String
	{
		switch item {
		case .text(let text):
			return "text:\(text)"
		case .richText(let attributed, let plainText):
			return "rich:\(String(attributed.characters)):\(plainText)"
		case .link(let text):
			return "link:\(text)"
		case .image(let image):
			return "image:\(image == nil ? "nil" : "present")"
		case .file(
			let name,
			let isZip,
			let isMissing,
			let missingReferenceIndex
		):
			return
				"file:\(name):\(isZip):\(isMissing):\(missingReferenceIndex.map(String.init) ?? "nil")"
		}
	}

	private func previewDescriptor(_ item: RegisterPreviewContentItem) -> String
	{
		switch item {
		case .text(let text):
			return "text:\(text)"
		case .richText(let attributed, let plainText):
			return "rich:\(String(attributed.characters)):\(plainText)"
		case .link(let text):
			return "link:\(text)"
		case .image(let data):
			return "image:\(data?.count ?? 0)"
		case .file(
			let name,
			let isZip,
			let isMissing,
			let missingReferenceIndex
		):
			return
				"file:\(name):\(isZip):\(isMissing):\(missingReferenceIndex.map(String.init) ?? "nil")"
		}
	}
}
