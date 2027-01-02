import Foundation
import Testing

@testable import Put

extension PutIntentServiceTests {
	@Test func latestExcludesLockedRegisterBinsAndErrorsForInaccessibleRequest()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let accessible = try store.createRegisterBin(
			name: "Accessible",
			color: .red,
			at: IntentFixtures.baseTime
		)
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .orange,
			at: IntentFixtures.baseTime
		)
		access.lockedBoardIDs.insert(locked.id)
		try IntentFixtures.saveRegister(
			in: store,
			on: accessible.id,
			text: "accessible",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
		)
		try IntentFixtures.saveRegister(
			in: store,
			on: locked.id,
			text: "secret",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
		)
		let service = PutIntentService(store: store, access: access)

		#expect(try await service.latestRegister()?.text == "accessible")
		#expect(
			try service.accessibleRegisterBins().map(\.id) == [
				RegisterBinIdentifiers.clipboardHistory, accessible.id,
			]
		)
		await #expect(
			throws: PutIntentError.registerBinInaccessible(locked.id)
		) {
			try await service.latestRegister(registerBinID: locked.id)
		}
		await #expect(throws: PutIntentError.registerBinInaccessible(locked.id))
		{
			try await service.latestRegister(
				kind: .text,
				registerBinID: locked.id
			)
		}
		let lockedRegisterID = try #require(
			try store.registers().first { $0.registerBinID == locked.id }?.id
		)
		#expect(try service.accessibleRegister(id: lockedRegisterID) == nil)

		let missingID = UUID()
		await #expect(throws: PutIntentError.registerBinNotFound(missingID)) {
			try await service.latestRegister(registerBinID: missingID)
		}
		#expect(
			PutIntentError.registerBinInaccessible(locked.id).errorDescription?
				.isEmpty == false
		)
		#expect(
			PutIntentError.registerBinInaccessible(locked.id).errorDescription?
				.localizedCaseInsensitiveContains("locked") == true
		)
		#expect(
			PutIntentError.registerBinNotFound(missingID).errorDescription?
				.localizedCaseInsensitiveContains("no longer exists") == true
		)
	}

	@Test func matchingRegistersUsesExistingSearchSemanticsAndAccessibility()
		async throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .blue,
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
			text: "Résumé locked",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
		)
		let service = PutIntentService(store: store, access: access)

		#expect(
			try await service.matchingRegisters(matching: "resume").map(\.id)
				== [
					accentedID, plainID,
				]
		)
		#expect(
			try await service.matchingRegisters(matching: "RÉSUMÉ").map(\.id)
				== [
					accentedID, plainID,
				]
		)
		#expect(
			try await service.matchingRegisters(matching: "final").map(\.id)
				== [accentedID]
		)
		#expect(
			try await service.matchingRegisters(matching: "").map(\.id) == [
				accentedID, plainID,
			]
		)
		#expect(
			try await service.matchingRegisters(matching: "not present").isEmpty
		)
	}
}
