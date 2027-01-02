import AppKit
import Foundation
import Testing

@testable import Put

extension GeneralSettingsModelTests {
	@Test
	func historyCapacityConfirmTrimsOnceAndPreservesCustomRegisterBins()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: GeneralSettingsFixtures.base
		)
		for index in 0..<105 {
			_ = try GeneralSettingsFixtures.saveText(
				"item \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		for index in 0..<3 {
			_ = try GeneralSettingsFixtures.saveText(
				"custom \(index)",
				on: custom.id,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		let model = GeneralSettingsFixtures.makeModel(store: store)
		#expect(HistoryCapacity.allowedCounts == [100, 1_000, 10_000, 100_000])
		#expect(
			HistoryCapacity.labels == ["100", "1,000", "10,000", "100,000"]
		)
		#expect(model.historyCapacity == 1_000)
		#expect(model.historyCapacityIndex == 1)

		let request = model.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: false
		)
		guard case .confirmationRequired(let confirmation) = request else {
			Issue.record("Expected confirmation for destructive reduction")
			return
		}
		#expect(model.historyCapacity == 1_000)
		#expect(
			model.confirmHistoryCapacityChange(
				confirmation,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 100)
		#expect(try store.historyCapacity() == 100)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.text == "item 104")
		#expect(history.last?.text == "item 5")
		#expect(try store.registers(onRegisterBin: custom.id).count == 3)

		for index in 105..<110 {
			_ = try GeneralSettingsFixtures.saveText(
				"item \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		try store.applyRemoteHistoryCapacity(
			100,
			updatedAt: GeneralSettingsFixtures.base
		)
		#expect(try store.clipboardHistoryRegisters().count == 100)

		for index in 110..<115 {
			_ = try GeneralSettingsFixtures.saveText(
				"item \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		try store.setHistoryCapacity(100)
		#expect(try store.clipboardHistoryRegisters().count == 100)
		#expect(try store.registers(onRegisterBin: custom.id).count == 3)
	}
}
