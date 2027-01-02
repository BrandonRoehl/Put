import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

extension SwiftDataRegisterLoaderTests {
	@Test func movingLegacyRegisterPreservesSearchableText() async throws {
		let store = try makeStore()
		let board = try store.createRegisterBin(
			name: "Custom",
			color: .green,
			at: base
		)
		let registerID = UUID()
		let snapshot = PasteboardSnapshot.plainText("Moved Legacy Needle")
		store.context.insert(
			Register(
				id: registerID,
				registerBinID: historyID,
				kindRawValue: RegisterKind.text.rawValue,
				text: "Moved Legacy Needle",
				snapshotPayload: try JSONEncoder().encode(snapshot),
				searchableText: nil,
				isSyncEligible: true,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			)
		)
		try store.context.save()

		let loader = SwiftDataRegisterLoader(container: store.container)
		_ = try await loader.summaries(onRegisterBin: historyID, matching: "")
		_ = try store.moveRegister(
			id: registerID,
			toRegisterBin: board.id,
			at: base
		)

		let moved = try await loader.summaries(
			onRegisterBin: board.id,
			matching: "moved legacy"
		)
		#expect(moved.visible.map(\.id) == [registerID])
	}

	@Test func savingRegistersPersistsDerivedSearchText() throws {
		let store = try makeStore()
		let register = try save(
			textRegister("Persisted Needle", time: 1, sourceApp: "Finder"),
			in: store
		)
		let model = try #require(try store.fetchRegister(id: register.id))
		let searchText = try #require(model.searchableText)
		#expect(searchText.contains("Persisted Needle"))
		#expect(searchText.contains("Finder"))
	}

	@Test func legacyRowsWithMissingSearchTextAreBackfilledInBackground()
		async throws
	{
		let store = try makeStore()
		let registerID = UUID()
		let snapshot = PasteboardSnapshot.plainText("Legacy Backfill Needle")
		let payload = try JSONEncoder().encode(snapshot)
		let model = Register(
			id: registerID,
			registerBinID: historyID,
			kindRawValue: RegisterKind.text.rawValue,
			text: "Legacy Backfill Needle",
			snapshotPayload: payload,
			searchableText: nil,
			isSyncEligible: true,
			captureTime: base,
			entryTime: base,
			updatedAt: base
		)
		store.context.insert(model)
		try store.context.save()

		let loader = SwiftDataRegisterLoader(container: store.container)
		let matching = try await loader.summaries(
			onRegisterBin: historyID,
			matching: "backfill"
		)
		#expect(matching.visible.map(\.id) == [registerID])
	}
}
