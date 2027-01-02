import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func searchMatchesComposedDecomposedPunctuationAndTieBreakOrder()
		async throws
	{
		let store = try makeStore()
		let composed = try save(
			textRegister("Café 100% [x] Unique?", time: 6, sourceApp: "Notes"),
			in: store
		)
		let decomposed = try save(
			textRegister(
				"Cafe\u{301} Decomposed",
				time: 5,
				sourceApp: "Café Source"
			),
			in: store
		)
		let linkSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.url,
					data: Data("https://example.com/Unique-Path?x=1&y=2".utf8)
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
				captureTime: base.addingTimeInterval(4),
				entryTime: base.addingTimeInterval(4),
				updatedAt: base.addingTimeInterval(4)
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
					displayName: "Re\u{301}sume\u{301}.PDF",
					originalPath: "/tmp/Resume.pdf",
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
		let tieLowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
		let tieHighID = UUID(
			uuidString: "00000000-0000-0000-0000-000000000002"
		)!
		let tieDate = base.addingTimeInterval(1)
		_ = try save(
			RegisterSnapshot(
				id: tieHighID,
				registerBinID: historyID,
				kind: .text,
				text: "Tie Match High",
				isSyncEligible: true,
				captureTime: tieDate,
				entryTime: tieDate,
				updatedAt: tieDate
			),
			in: store
		)
		_ = try save(
			RegisterSnapshot(
				id: tieLowID,
				registerBinID: historyID,
				kind: .text,
				text: "Tie match Low",
				isSyncEligible: true,
				captureTime: tieDate,
				entryTime: tieDate,
				updatedAt: tieDate
			),
			in: store
		)

		let loader = SwiftDataRegisterLoader(container: store.container)
		let all = try await loader.summaries(
			onRegisterBin: historyID,
			matching: ""
		)
		#expect(
			all.active.map(\.id) == [
				composed.id, decomposed.id, link.id, file.id, tieLowID,
				tieHighID,
			]
		)
		#expect(all.visible == all.active)

		let cafe = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "CAFE"
		)
		#expect(cafe.visible.map(\.id) == [composed.id, decomposed.id])
		#expect(cafe.active.map(\.id) == all.active.map(\.id))

		let decomposedQuery = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "cafe\u{301}"
		)
		#expect(
			decomposedQuery.visible.map(\.id) == [composed.id, decomposed.id]
		)

		let punctuation = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "100% [x] unique?"
		)
		#expect(punctuation.visible.map(\.id) == [composed.id])
		let percent = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "%"
		)
		#expect(percent.visible.map(\.id) == [composed.id])
		let brackets = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "[x]"
		)
		#expect(brackets.visible.map(\.id) == [composed.id])

		let linkMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "unique-path?x=1&y=2"
		)
		#expect(linkMatch.visible.map(\.id) == [link.id])

		let fileMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "re\u{301}sume\u{301}.pdf"
		)
		#expect(fileMatch.visible.map(\.id) == [file.id])

		let sourceMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "cafe\u{301} source"
		)
		#expect(sourceMatch.visible.map(\.id) == [decomposed.id])

		let tieMatch = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "tie match"
		)
		#expect(tieMatch.visible.map(\.id) == [tieLowID, tieHighID])
	}
}
