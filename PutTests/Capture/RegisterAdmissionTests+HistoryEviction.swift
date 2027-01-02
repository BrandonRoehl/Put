import Foundation
import Testing

@testable import Put

extension RegisterAdmissionTests {
	@Test func customRegisterBinOwnerIsUnlimitedAndUntouchedByHistoryEviction()
		throws
	{
		let store = try makeStoreWithHistory()
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: base
		)
		try store.setSetting("1", forKey: HistoryCapacity.settingKey)

		for index in 0..<3 {
			try store.saveRegister(
				textRegister(
					owner: custom.id,
					text: "custom \(index)",
					at: base.addingTimeInterval(Double(index))
				)
			)
		}
		try store.saveRegister(
			textRegister(
				owner: historyID,
				text: "old history",
				at: base.addingTimeInterval(10)
			)
		)
		try store.saveRegister(
			textRegister(
				owner: historyID,
				text: "new history",
				at: base.addingTimeInterval(11)
			)
		)

		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text)
				== ["custom 2", "custom 1", "custom 0"]
		)
		#expect(
			try store.clipboardHistoryRegisters().map(\.text) == ["new history"]
		)
		#expect(
			try store.registers(onRegisterBin: custom.id).count == 3
		)
	}

	@Test func canonicalAdmissionEvictsHistoryOverflowWithoutSeparateTrim()
		throws
	{
		let store = try makeStoreWithHistory()
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: base
		)
		try store.setSetting("2", forKey: HistoryCapacity.settingKey)
		let old = textRegister(owner: historyID, text: "old", at: base)
		let middle = textRegister(
			owner: historyID,
			text: "middle",
			at: base.addingTimeInterval(1)
		)
		let newest = textRegister(
			owner: historyID,
			text: "newest",
			at: base.addingTimeInterval(2)
		)
		let customRegister = textRegister(
			owner: custom.id,
			text: "custom",
			at: base
		)

		try store.saveRegister(old)
		try store.saveRegister(middle)
		try store.saveRegister(newest)
		try store.saveRegister(customRegister)

		let expected = [newest, middle, customRegister].sorted {
			StorageSnapshotSorting.registers($0, $1)
		}
		#expect(try StorageFixtures.persistedRegisters(of: store) == expected)
		#expect(
			try store.clipboardHistoryRegisters().map(\.id) == [
				newest.id, middle.id,
			]
		)
		#expect(try store.register(id: old.id) == nil)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.id) == [
				customRegister.id
			]
		)
	}
}
