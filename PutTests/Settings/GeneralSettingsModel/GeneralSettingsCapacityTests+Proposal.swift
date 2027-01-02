import Foundation
import Testing

@testable import Put

enum CapacityProposalError: Error, Equatable {
	case failed
}

extension GeneralSettingsCapacityTests {
	func confirmationValue(
		from result: HistoryCapacityApplyResult
	) -> HistoryCapacityConfirmation? {
		if case .confirmationRequired(let confirmation) = result {
			return confirmation
		}
		return nil
	}

	@Test func eachAllowedStopStagesOnlyDestructiveReductions() throws {
		let store = try seededStore(historyCount: 101)
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)

		let stopped = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		#expect(stopped.proposedCount == 100)
		#expect(stopped.committedCount == 1_000)
		#expect(stopped.localCount == 101)
		#expect(stopped.localRemovalCount == 1)
		#expect(stopped.isDestructive)
		#expect(dataChanges == 0)
		#expect(try store.clipboardHistoryRegisters().count == 101)

		#expect(
			model.requestHistoryCapacityChange(
				to: 1_000,
				syncEnabled: false
			) == .unchanged
		)
		#expect(
			model.requestHistoryCapacityChange(
				to: 10_000,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 10_000)
		#expect(dataChanges == 1)
		#expect(try store.clipboardHistoryRegisters().count == 101)

		#expect(
			model.requestHistoryCapacityChange(
				to: 100_000,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 100_000)
		#expect(dataChanges == 2)

		#expect(
			model.requestHistoryCapacityChange(
				to: 1_000,
				syncEnabled: false
			) == .committed
		)
		#expect(model.historyCapacity == 1_000)
		#expect(dataChanges == 3)
		#expect(try store.clipboardHistoryRegisters().count == 101)
	}

	@Test func draftingDownAndBackDoesNotSaveOrCallBackThenConfirmEvictsOne()
		throws
	{
		let store = try seededStore(historyCount: 101)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .blue,
			at: base
		)
		for index in 0..<2 {
			_ = try GeneralSettingsFixtures.saveText(
				"custom \(index)",
				on: custom.id,
				at: base.addingTimeInterval(Double(index)),
				in: store
			)
		}
		let registersBefore = try StorageFixtures.persistedRegisters(of: store)
		let boardsBefore = try StorageFixtures.persistedRegisterBins(of: store)
		let revisionBefore = store.projectionRevision
		var dataChanges = 0
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { dataChanges += 1 }
		)
		store.injectedSaveFailure = CapacityProposalError.failed

		let down = model.requestHistoryCapacityChange(
			to: 100,
			syncEnabled: false
		)
		#expect(confirmationValue(from: down)?.isDestructive == true)
		#expect(
			model.requestHistoryCapacityChange(
				to: 1_000,
				syncEnabled: false
			) == .unchanged
		)

		#expect(store.injectedSaveFailure != nil)
		#expect(store.projectionRevision == revisionBefore)
		#expect(dataChanges == 0)
		#expect(try store.historyCapacity() == 1_000)
		#expect(
			try StorageFixtures.persistedSetting(
				forKey: HistoryCapacity.settingKey,
				of: store
			) == nil
		)
		#expect(
			try StorageFixtures.persistedRegisters(of: store)
				== registersBefore
		)
		#expect(
			try StorageFixtures.persistedRegisterBins(of: store)
				== boardsBefore
		)

		store.injectedSaveFailure = nil
		let fresh = try #require(
			confirmationValue(
				from: model.requestHistoryCapacityChange(
					to: 100,
					syncEnabled: false
				)
			)
		)
		#expect(
			model.confirmHistoryCapacityChange(
				fresh,
				syncEnabled: false
			) == .committed
		)
		#expect(dataChanges == 1)
		#expect(model.historyCapacity == 100)
		#expect(store.projectionRevision == revisionBefore + 1)
		let history = try store.clipboardHistoryRegisters()
		#expect(history.count == 100)
		#expect(history.first?.text == "item 100")
		#expect(history.last?.text == "item 1")
		#expect(
			try store.register(
				id: try #require(
					registersBefore.first { $0.text == "item 0" }?.id
				)
			) == nil
		)
		#expect(try store.registers(onRegisterBin: custom.id).count == 2)
	}
}
