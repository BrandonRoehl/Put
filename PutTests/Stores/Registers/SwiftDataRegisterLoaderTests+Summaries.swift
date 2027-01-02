import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func summariesAreOrderedAndSearchUsesDerivedTextAcrossFields()
		async throws
	{
		let store = try makeStore()
		let oldest = try save(
			textRegister("Oldest", time: 1, sourceApp: "Notes"),
			in: store
		)
		let linkSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com/Unique-Path".utf8)
				)
			])
		])
		let link = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .link,
				snapshotPayload: try JSONEncoder().encode(linkSnapshot),
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(2),
				entryTime: base.addingTimeInterval(2),
				updatedAt: base.addingTimeInterval(2)
			),
			in: store
		)
		let metadata = LocalRegisterMetadata(
			storageMode: .reference,
			files: [
				FileReferenceMetadata(
					itemIndex: 0,
					representationIndex: 0,
					elementIndex: 0,
					displayName: "Référencé Doc.pdf",
					originalPath: "/tmp/Referenced Doc.pdf",
					kind: .securityScopedBookmark(Data())
				)
			]
		)
		let file = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .files,
				localMetadataPayload: try JSONEncoder().encode(metadata),
				isSyncEligible: false,
				captureTime: base.addingTimeInterval(3),
				entryTime: base.addingTimeInterval(3),
				updatedAt: base.addingTimeInterval(3)
			),
			in: store
		)
		let newest = try save(textRegister("Café Newest", time: 4), in: store)
		let otherBoard = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base
		)
		let otherDate = base.addingTimeInterval(5)
		_ = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: otherBoard.id,
				kind: .text,
				text: "Other Board",
				captureTime: otherDate,
				entryTime: otherDate,
				updatedAt: otherDate
			),
			in: store
		)

		let loader = SwiftDataRegisterLoader(container: store.container)
		let all = try await loader.summaries(
			onRegisterBin: historyID,
			matching: ""
		)
		#expect(
			all.active.map(\.id) == [newest.id, file.id, link.id, oldest.id]
		)
		#expect(
			all.visible.map(\.id) == [newest.id, file.id, link.id, oldest.id]
		)

		let cafe = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "CAFE"
		)
		#expect(
			cafe.active.map(\.id) == [newest.id, file.id, link.id, oldest.id]
		)
		#expect(cafe.visible.map(\.id) == [newest.id])

		let linkMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "unique-path"
		)
		#expect(linkMatch.visible.map(\.id) == [link.id])

		let fileMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "reference doc"
		)
		#expect(fileMatch.visible.map(\.id) == [file.id])

		let appMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "notes"
		)
		#expect(appMatch.visible.map(\.id) == [oldest.id])
	}
}
