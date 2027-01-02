import Foundation
import Testing

@testable import Put

extension LocalRegisterLoaderTests {
	@Test
	func localAdapterMatchesProductionSummariesSearchPresentationsAndSnapshots()
		async throws
	{
		let store = try makeStore()
		let oldest = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .text,
				text: "Café Notes",
				sourceAppName: "Notes",
				isSyncEligible: true,
				captureTime: base,
				entryTime: base,
				updatedAt: base
			),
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
				captureTime: base.addingTimeInterval(1),
				entryTime: base.addingTimeInterval(1),
				updatedAt: base.addingTimeInterval(1)
			),
			in: store
		)
		let newest = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: historyID,
				kind: .text,
				text: "Newest",
				sourceAppName: "Safari",
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(2),
				entryTime: base.addingTimeInterval(2),
				updatedAt: base.addingTimeInterval(2)
			),
			in: store
		)
		let otherBoard = try store.createRegisterBin(
			name: "Other",
			color: .blue,
			at: base
		)
		_ = try save(
			RegisterSnapshot(
				id: UUID(),
				registerBinID: otherBoard.id,
				kind: .text,
				text: "Other board",
				isSyncEligible: true,
				captureTime: base.addingTimeInterval(3),
				entryTime: base.addingTimeInterval(3),
				updatedAt: base.addingTimeInterval(3)
			),
			in: store
		)
		let snapshots = try store.registers()
		let now = fixedNow
		let makePresentation: SwiftDataRegisterLoader.PresentationBuilder = {
			RegisterCardPresentationBuilder.make(
				register: $0,
				missingReferences: $1,
				now: now
			)
		}
		let production = SwiftDataRegisterLoader(
			container: store.container,
			makePresentation: makePresentation
		)
		let local = LocalRegisterLoader(
			registers: snapshots,
			makePresentation: makePresentation
		)

		for query in ["", "CAFE", "unique-path", "safari", "missing"] {
			let expected = try await production.summaries(
				onRegisterBin: historyID,
				matching: query
			)
			let actual = try await local.summaries(
				onRegisterBin: historyID,
				matching: query
			)
			#expect(actual == expected)
		}
		#expect(
			try await local.summaries(
				onRegisterBin: otherBoard.id,
				matching: ""
			).active
				.count == 1
		)

		let requested = [link.id, oldest.id, newest.id, oldest.id, UUID()]
		let expectedLoaded = try await production.loadRegisters(ids: requested)
		let actualLoaded = try await local.loadRegisters(ids: requested)
		#expect(actualLoaded.map(\.snapshot) == expectedLoaded.map(\.snapshot))
		#expect(
			actualLoaded.map(\.presentation.metadata)
				== expectedLoaded.map(\.presentation.metadata)
		)
		#expect(
			actualLoaded.map(\.presentation.missingReferences)
				== expectedLoaded.map(\.presentation.missingReferences)
		)

		#expect(try await local.loadSnapshot(id: newest.id) == newest)
		#expect(try await local.loadSnapshot(id: UUID()) == nil)
		#expect(await local.canCommit(newest))
		#expect(await production.canCommit(newest))
	}

	@Test func previewFixturesLoadWithoutSwiftDataContainer() async throws {
		let loader = LocalRegisterLoader.preview()
		let summaries = try await loader.summaries(
			onRegisterBin: RegisterBinIdentifiers.clipboardHistory,
			matching: ""
		)
		#expect(summaries.active.count == 3)
		let loaded = try await loader.loadRegisters(
			ids: summaries.active.map(\.id)
		)
		#expect(loaded.count == 3)
		#expect(loaded.allSatisfy { $0.snapshot.text != nil })
	}
}
