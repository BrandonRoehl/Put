import Foundation
import Testing

@testable import Put

extension SwiftDataRegisterLoaderRegisterBinSearchTests {
	@Test func multiRegisterBinSearchMatchesAcrossFieldsAndBackfillsLegacyRows()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .green,
			at: base
		)
		let richData = try #require(
			RichTextCodec.encode(
				NSAttributedString(string: "Café Rich Needle"),
				type: .rtf
			)
		)
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: boardA.id,
			kind: .richText,
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot(items: [
					PasteboardItemSnapshot(representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.rtf,
							data: richData
						)
					])
				])
			),
			isSyncEligible: true,
			captureTime: base.addingTimeInterval(2),
			entryTime: base.addingTimeInterval(2),
			updatedAt: base.addingTimeInterval(2)
		)
		try store.saveRegister(rich)
		try store.saveRegister(
			textRegister(
				"UniqueA",
				boardID: boardA.id,
				time: 3
			)
		)
		let sourceNote = textRegister(
			"Cafe Source Note",
			boardID: boardB.id,
			time: 1
		)
		try store.saveRegister(sourceNote)
		let legacyID = UUID()
		try SearchBackfillFixtures.insertLegacy(
			into: store,
			id: legacyID,
			registerBinID: boardB.id,
			text: "Legacy Café Note",
			entryTime: base.addingTimeInterval(4)
		)
		try store.context.save()

		let loader = SwiftDataRegisterLoader(
			container: store.container,
			searchTextBackfillBatchSize: 2
		)
		let result = try await loader.summaries(
			onRegisterBins: [boardA.id, boardB.id],
			matching: "cafe"
		)
		#expect(result.visible.map(\.id) == [legacyID, rich.id, sourceNote.id])
		#expect(try SearchBackfillFixtures.hasCompletionMarker(in: store))
	}

	@Test func cancelsAfterFirstMultiRegisterBinFetchBeforeSearchFetch()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .green,
			at: base
		)
		try store.saveRegister(
			textRegister("Needle One", boardID: boardA.id, time: 1)
		)
		try store.saveRegister(
			textRegister("Needle Two", boardID: boardB.id, time: 2)
		)
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { observation in
				fetches.record(observation)
				if case .summaries = observation.purpose {
					withUnsafeCurrentTask { $0?.cancel() }
				}
			}
		)

		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.summaries(
					onRegisterBins: [boardA.id, boardB.id],
					matching: "needle"
				)
			}.value
		}
		let summaryFetches = fetches.observations.filter {
			if case .summaries = $0.purpose { return true }
			return false
		}
		#expect(summaryFetches.count == 1)
		#expect(
			summaryFetches.first?.properties == [
				"id", "entryTime", "registerBinID",
			]
		)
	}

	@Test func sourceAppFetchHonorsCancellationAfterStorageRead() async throws {
		let store = try makeStore()
		try store.saveRegister(
			filteredRegister(
				"Needle",
				boardID: historyID,
				bundleID: "com.apple.Safari",
				sourceAppName: "Safari",
				captureTime: base
			)
		)
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { observation in
				if observation.purpose == .sourceApps {
					withUnsafeCurrentTask { $0?.cancel() }
				}
			}
		)
		await #expect(throws: CancellationError.self) {
			_ = try await Task {
				try await loader.sourceApps(onRegisterBins: [historyID])
			}.value
		}
	}
}
