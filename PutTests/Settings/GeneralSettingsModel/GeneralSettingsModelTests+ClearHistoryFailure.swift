import Foundation
import Testing

@testable import Put

private enum ClearHistoryInjectedError: Error, Equatable {
	case failed
}

extension GeneralSettingsModelTests {
	@Test
	func failedClearKeepsScopedHistoryForRetryAndPublishesOnlyOnSuccess()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .green,
			at: GeneralSettingsFixtures.base
		)
		for index in 0..<2 {
			_ = try GeneralSettingsFixtures.saveText(
				"history \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		_ = try GeneralSettingsFixtures.saveText(
			"custom",
			on: custom.id,
			at: GeneralSettingsFixtures.base.addingTimeInterval(5),
			in: store
		)
		var observedFetches: [Int] = []
		store.registerFetchObserver = { _, count in
			observedFetches.append(count)
		}
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		let persistedBefore = try StorageFixtures.persistedRegisters(of: store)
		store.injectedSaveFailure = ClearHistoryInjectedError.failed

		#expect(model.clearClipboardHistory() == .failed)
		#expect(
			model.clearClipboardHistoryError
				== ClearClipboardHistoryCopy.failureMessage
		)
		#expect(dataChanges == 0)
		#expect(observedFetches == [2])
		#expect(store.injectedSaveFailure == nil)
		#expect(
			try StorageFixtures.persistedRegisters(of: store) == persistedBefore
		)
		#expect(try store.clipboardHistoryRegisters().count == 2)
		#expect(try store.registers(onRegisterBin: custom.id).count == 1)

		#expect(model.clearClipboardHistory() == .cleared(2))
		#expect(model.clearClipboardHistoryError == nil)
		#expect(dataChanges == 1)
		#expect(observedFetches == [2, 2])
		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"custom"
			]
		)

		#expect(model.clearClipboardHistory() == .cleared(0))
		#expect(model.clearClipboardHistoryError == nil)
		#expect(dataChanges == 1)
		#expect(observedFetches == [2, 2, 0])
	}

	@Test func dismissingClearFailureKeepsDataAndAllowsLaterRetry() throws {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		_ = try GeneralSettingsFixtures.saveText(
			"history",
			on: RegisterBinIdentifiers.clipboardHistory,
			at: GeneralSettingsFixtures.base,
			in: store
		)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		store.injectedSaveFailure = ClearHistoryInjectedError.failed

		#expect(model.clearClipboardHistory() == .failed)
		#expect(model.clearClipboardHistoryError != nil)
		model.dismissClearClipboardHistoryError()
		#expect(model.clearClipboardHistoryError == nil)
		#expect(try store.clipboardHistoryRegisters().count == 1)
		#expect(dataChanges == 0)

		#expect(model.clearClipboardHistory() == .cleared(1))
		#expect(model.clearClipboardHistoryError == nil)
		#expect(dataChanges == 1)
	}
}
