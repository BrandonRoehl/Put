import Foundation
import Testing

@testable import Put

struct SearchCreateIntentTests {
	let historyID = RegisterBinIdentifiers.clipboardHistory
	let base = IntentFixtures.baseTime

	@Test func searchFiltersByQueryKindRegisterBinAndExcludesLockedBoards()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		access.lockedBoardIDs.insert(locked.id)

		let accentedID = UUID()
		let plainID = UUID()
		let linkID = UUID()
		let lockedID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: accentedID,
			on: historyID,
			text: "Résumé final",
			entryTime: base.addingTimeInterval(10)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: plainID,
			on: work.id,
			text: "Resume draft",
			entryTime: base.addingTimeInterval(5)
		)
		let linkSnapshot = PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.url,
							data: Data("https://example.com/resume".utf8)
						)
					]
				)
			]
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: linkID,
			on: work.id,
			kind: .link,
			snapshotPayload: try JSONEncoder().encode(linkSnapshot),
			entryTime: base.addingTimeInterval(15)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: lockedID,
			on: locked.id,
			text: "Resume secret",
			entryTime: base.addingTimeInterval(100)
		)
		let service = PutIntentService(
			store: store,
			access: access,
			now: { self.base }
		)

		#expect(
			try await service.searchRegisters(query: "resume").map(\.id)
				== [linkID, accentedID, plainID]
		)
		#expect(
			try await service.searchRegisters(query: "RÉSUMÉ").map(\.id)
				== [linkID, accentedID, plainID]
		)
		#expect(
			try await service.searchRegisters(query: "final").map(\.id) == [
				accentedID
			]
		)
		#expect(
			try await service.searchRegisters(query: "resume", kind: .link).map(
				\.id
			) == [linkID]
		)
		#expect(
			try await service.searchRegisters(
				query: "resume",
				registerBinID: work.id
			).map(\.id)
				== [linkID, plainID]
		)
		#expect(
			try await service.searchRegisters(
				query: "resume",
				kind: .text,
				registerBinID: work.id
			).map(\.id) == [plainID]
		)
		#expect(try await service.searchRegisters(query: "secret").isEmpty)

		let lockedIDForError = locked.id
		await #expect(
			throws: PutIntentError.registerBinInaccessible(lockedIDForError)
		) {
			try await service.searchRegisters(
				query: "resume",
				registerBinID: lockedIDForError
			)
		}
		let missingID = UUID()
		await #expect(throws: PutIntentError.registerBinNotFound(missingID)) {
			try await service.searchRegisters(
				query: "resume",
				registerBinID: missingID
			)
		}
	}

	@Test func searchOrdersNewestEnteredAndBoundsLimit() async throws {
		let store = try IntentFixtures.makeStore()
		let service = PutIntentService(store: store, now: { self.base })
		var savedIDs: [UUID] = []
		for index in 0..<55 {
			let id = UUID()
			savedIDs.append(id)
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: historyID,
				text: "Needle \(index)",
				entryTime: base.addingTimeInterval(Double(index))
			)
		}
		let tieDate = base.addingTimeInterval(1_000)
		let tieHighID = UUID(
			uuidString: "00000000-0000-0000-0000-000000000002"
		)!
		let tieLowID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
		try IntentFixtures.saveRegister(
			in: store,
			id: tieHighID,
			on: historyID,
			text: "Needle tie high",
			entryTime: tieDate
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: tieLowID,
			on: historyID,
			text: "Needle tie low",
			entryTime: tieDate
		)

		let defaultResults = try await service.searchRegisters(query: "needle")
		#expect(defaultResults.count == PutIntentService.defaultSearchLimit)
		#expect(defaultResults.first?.id == tieLowID)
		#expect(defaultResults[1].id == tieHighID)
		#expect(
			defaultResults.dropFirst(2).map(\.id)
				== Array(savedIDs.suffix(8).reversed())
		)
		#expect(
			try await service.searchRegisters(query: "needle", limit: 2).map(
				\.id
			)
				== [tieLowID, tieHighID]
		)
		#expect(
			try await service.searchRegisters(query: "needle", limit: 0).isEmpty
		)
		#expect(
			try await service.searchRegisters(query: "needle", limit: -5)
				.isEmpty
		)
		let capped = try await service.searchRegisters(
			query: "needle",
			limit: 100
		)
		#expect(capped.count == PutIntentService.maximumSearchLimit)
		#expect(capped.first?.id == tieLowID)
	}
}
