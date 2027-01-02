import Foundation
import Testing

@testable import Put

struct PutIntentServiceTests {
	@Test func latestOrdersByEntryTimeThenRegisterBinOrderThenID() async throws
	{
		let store = try IntentFixtures.makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .red,
			at: IntentFixtures.baseTime
		)
		let boardB = try store.createRegisterBin(
			name: "B",
			color: .blue,
			at: IntentFixtures.baseTime
		)
		let idA1 = UUID(uuidString: "00000000-0000-0000-0000-000000000010")!
		let idA2 = UUID(uuidString: "00000000-0000-0000-0000-000000000020")!
		let idB1 = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
		let historyID = RegisterBinIdentifiers.clipboardHistory
		try IntentFixtures.saveRegister(
			in: store,
			on: historyID,
			text: "oldest",
			entryTime: IntentFixtures.baseTime
		)
		try IntentFixtures.saveRegister(
			in: store,
			on: historyID,
			text: "no entry time",
			entryTime: nil
		)
		let tie = IntentFixtures.baseTime.addingTimeInterval(10)
		try IntentFixtures.saveRegister(
			in: store,
			id: idA1,
			on: boardA.id,
			text: "A1",
			entryTime: tie
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idA2,
			on: boardA.id,
			text: "A2",
			entryTime: tie
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: idB1,
			on: boardB.id,
			text: "B1",
			entryTime: tie
		)

		let service = PutIntentService(store: store)
		#expect(try await service.latestRegister()?.id == idA1)
		try store.deleteRegister(id: idA1)
		#expect(try await service.latestRegister()?.id == idA2)
		try store.deleteRegister(id: idA2)
		#expect(try await service.latestRegister()?.id == idB1)

		let later = tie.addingTimeInterval(5)
		let newestID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: newestID,
			on: historyID,
			text: "newest",
			entryTime: later
		)
		#expect(try await service.latestRegister()?.id == newestID)
	}

	@Test func latestFiltersByKindAndRegisterBin() async throws {
		let store = try IntentFixtures.makeStore()
		let work = try store.createRegisterBin(
			name: "Work",
			color: .green,
			at: IntentFixtures.baseTime
		)
		let linkID = UUID()
		let textID = UUID()
		let customTextID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: linkID,
			on: RegisterBinIdentifiers.clipboardHistory,
			kind: .link,
			text: "https://example.com",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(10)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: textID,
			on: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "latest text",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(20)
		)
		try IntentFixtures.saveRegister(
			in: store,
			id: customTextID,
			on: work.id,
			kind: .text,
			text: "custom text",
			entryTime: IntentFixtures.baseTime.addingTimeInterval(5)
		)

		let service = PutIntentService(store: store)
		#expect(try await service.latestRegister()?.id == textID)
		#expect(try await service.latestRegister(kind: .link)?.id == linkID)
		#expect(try await service.latestRegister(kind: .text)?.id == textID)
		#expect(try await service.latestRegister(kind: .image) == nil)
		#expect(
			try await service.latestRegister(registerBinID: work.id)?.id
				== customTextID
		)
		#expect(
			try await service.latestRegister(
				kind: .text,
				registerBinID: RegisterBinIdentifiers.clipboardHistory
			)?.id == textID
		)
		#expect(
			try await service.latestRegister(
				kind: .link,
				registerBinID: work.id
			) == nil
		)
	}
}
