import Foundation
import Testing

@testable import Put

extension SearchCreateIntentTests {
	@Test func createTextRegisterBuildsCompleteSnapshotAdmitsAndRefreshes()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let timestamp = base.addingTimeInterval(42)
		let service = PutIntentService(store: store, now: { timestamp })
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		let text = "  Hello\nworld ✅ "
		let register = try service.createTextRegister(text: text)
		#expect(register.kind == .text)
		#expect(register.text == text)
		#expect(register.registerBinID == historyID)
		#expect(register.captureTime == timestamp)
		#expect(register.entryTime == timestamp)
		#expect(register.updatedAt == timestamp)
		#expect(register.isSyncEligible)
		#expect(register.isProjectionEligible)
		#expect(register.localPayload == nil)
		#expect(register.localMetadataPayload == nil)

		let snapshot = try #require(register.capturedSnapshot)
		#expect(snapshot == .plainText(text))
		#expect(snapshot.items.count == 1)
		#expect(
			snapshot.items[0].representations == [
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data(text.utf8)
				)
			]
		)
		#expect(try store.register(id: register.id) == register)
		#expect(
			try store.fetchRegister(id: register.id)?.searchableText?.contains(
				"Hello"
			) == true
		)
		let projection = try store.projectionSnapshot()
		#expect(projection.registers.map(\.id) == [register.id])
		#expect(projection.registers.first?.kind == .text)
		#expect(
			projection.registers.first?.payloadData
				== register.syncSafeSnapshotPayload
		)
		#expect(refreshCount == 1)

		let urlLikeText = "https://example.com"
		let textRegister = try service.createTextRegister(text: urlLikeText)
		#expect(textRegister.kind == .text)
		#expect(textRegister.text == urlLikeText)
		#expect(refreshCount == 2)
	}

	@Test func createTextRegisterRejectsInvalidInputAndInaccessibleTargets()
		throws
	{
		let store = try IntentFixtures.makeStore()
		let access = FakeRegisterBinAccess()
		let locked = try store.createRegisterBin(
			name: "Locked",
			color: .red,
			at: base
		)
		access.lockedBoardIDs.insert(locked.id)
		let service = PutIntentService(
			store: store,
			access: access,
			now: { self.base }
		)
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }

		for text in ["", "   ", "\n\t  "] {
			#expect(throws: PutIntentError.blankText) {
				try service.createTextRegister(text: text)
			}
		}
		let lockedID = locked.id
		#expect(throws: PutIntentError.registerBinInaccessible(lockedID)) {
			try service.createTextRegister(
				text: "hello",
				registerBinID: lockedID
			)
		}
		let missingID = UUID()
		#expect(throws: PutIntentError.registerBinNotFound(missingID)) {
			try service.createTextRegister(
				text: "hello",
				registerBinID: missingID
			)
		}
		#expect(try store.registers().isEmpty)
		#expect(refreshCount == 0)

		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .green,
			at: base
		)
		let register = try service.createTextRegister(
			text: "custom target",
			registerBinID: custom.id
		)
		#expect(register.registerBinID == custom.id)
		#expect(try store.register(id: register.id)?.registerBinID == custom.id)
		#expect(refreshCount == 1)
	}

	@Test func createTextRegisterDefaultsToHistoryAndAppliesCapacityEviction()
		throws
	{
		let store = try IntentFixtures.makeStore()
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: base
		)
		let oldID = UUID()
		try IntentFixtures.saveRegister(
			in: store,
			id: oldID,
			on: historyID,
			text: "old",
			entryTime: base
		)
		let middle = try IntentFixtures.saveRegister(
			in: store,
			on: historyID,
			text: "middle",
			entryTime: base.addingTimeInterval(1)
		)
		try IntentFixtures.saveRegister(
			in: store,
			on: custom.id,
			text: "custom",
			entryTime: base
		)

		let now = base.addingTimeInterval(2)
		let service = PutIntentService(store: store, now: { now })
		var refreshCount = 0
		service.onStoreMutated = { refreshCount += 1 }
		let created = try service.createTextRegister(text: "new")

		#expect(created.registerBinID == historyID)
		#expect(created.entryTime == now)
		#expect(try store.register(id: oldID) == nil)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				created.id, middle.id,
			]
		)
		#expect(try store.registers(onRegisterBin: custom.id).count == 1)
		#expect(refreshCount == 1)
	}
}
