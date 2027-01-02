import AppIntents
import Foundation
import Testing

@testable import Put

extension EntityQueryTests {
	@Test
	func registerQueryFiltersLockedAndSupportsCaseDiacriticSearchAndBounds()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let services = PutAppServices(store: store, access: access)
		let work = try store.createRegisterBin(
			name: "Work",
			color: .purple,
			at: IntentFixtures.baseTime
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .gray,
			at: IntentFixtures.baseTime
		)
		access.lockedBoardIDs.insert(locked.id)
		let accentedID = UUID()
		let plainID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: plainID,
			on: work.id,
			text: "Resume draft",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(5)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: accentedID,
			on: RegisterBinIdentifiers.clipboardHistory,
			text: "Résumé final",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
		)
		try IntentFixtures.saveRegister(
			in: store,
			on: locked.id,
			text: "Résumé secret",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(100)
		)
		let query = RegisterEntityQuery(services: services)

		let all = try await query.entities(matching: "")
		#expect(all.map(\.id) == [accentedID, plainID])
		let search = try await query.entities(matching: "resume")
		#expect(search.map(\.id) == [accentedID, plainID])
		let accented = try await query.entities(matching: "RÉSUMÉ")
		#expect(accented.map(\.id) == [accentedID, plainID])
		let unique = try await query.entities(matching: "final")
		#expect(unique.map(\.id) == [accentedID])

		let suggested = try await query.suggestedEntities()
		#expect(suggested.map(\.id) == [accentedID, plainID])

		var expectedNewestIDs: [UUID] = []
		for index in 0..<25 {
			let id = UUID()
			expectedNewestIDs.append(id)
			try IntentFixtures.saveRegister(
				in: store,
				id: id,
				on: work.id,
				text: "Bulk \(index)",
				entryTime: IntentFixtures.baseTime.addingTimeInterval(
					Double(1_000 + index)
				)
			)
		}
		let bounded = try await query.suggestedEntities()
		#expect(bounded.count == RegisterEntityQuery.suggestedLimit)
		#expect(bounded.first?.id == expectedNewestIDs.last)
		#expect(bounded.last?.id == expectedNewestIDs[5])
	}

	@Test func latestIntentMapsEntitiesAndRejectsLockedRegisterBinEntity()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let services = PutAppServices(store: store, access: access)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: IntentFixtures.baseTime
		)
		access.lockedBoardIDs.insert(locked.id)
		let linkID = UUID()
		let textID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: linkID,
			on: RegisterBinIdentifiers.clipboardHistory,
			kind: .link,
			text: "https://example.com",
			sourceAppName: "Safari",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: textID,
			on: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "newer text",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(30)
		)
		try IntentFixtures.saveRegister(
			in: store,
			on: locked.id,
			text: "locked newest",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(100)
		)

		let latestLink = try #require(
			try await GetLatestRegisterIntent.resolve(
				kind: .link,
				registerBin: nil,
				services: services
			)
		)
		#expect(latestLink.id == linkID)
		#expect(latestLink.registerBinName == "Clipboard History")
		#expect(latestLink.sourceAppName == "Safari")
		let noImage = try await GetLatestRegisterIntent.resolve(
			kind: .image,
			registerBin: nil,
			services: services
		)
		#expect(noImage == nil)
		let unlockedBoardEntity = RegisterBinEntity(
			snapshot: RegisterBinSnapshot.clipboardHistory()
		)
		let latestAny = try await GetLatestRegisterIntent.resolve(
			kind: .any,
			registerBin: unlockedBoardEntity,
			services: services
		)
		#expect(latestAny?.id == textID)
		let lockedEntity = RegisterBinEntity(
			snapshot: try #require(try store.registerBin(id: locked.id))
		)
		await #expect(
			throws: PutIntentError.registerBinInaccessible(locked.id)
		) {
			try await GetLatestRegisterIntent.resolve(
				kind: .any,
				registerBin: lockedEntity,
				services: services
			)
		}
	}
}
