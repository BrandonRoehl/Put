import Foundation
import Testing

@testable import Put

extension SyncModelTests {
	@Test func persistedOnRestoresAfterAvailabilityCheck() async throws {
		let store = try StorageFixtures.makeStore()
		let factory = SyncTestTransportFactory()
		let checker = FakeCloudAccountChecker()
		let (first, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory,
			checker: checker
		)
		await first.setEnabled(true)
		#expect(try store.iCloudSyncEnabled())

		let secondFactory = SyncTestTransportFactory()
		let (second, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: secondFactory,
			checker: checker
		)
		#expect(!second.isEnabled)
		#expect(second.status == .off)
		await second.restoreIfNeeded()
		#expect(second.isEnabled)
		#expect(second.status == .on)
		#expect(secondFactory.transports.count == 1)
	}

	@Test func cloudAccountCheckerSkipsCloudKitProbeWithoutEntitlement() async {
		var checkCount = 0
		let checker = SystemCloudAccountChecker {
			checkCount += 1
			return false
		}
		#expect(await checker.checkAvailability() == .missingEntitlement)
		#expect(checkCount == 1)
	}

	@Test func statusLabelsAndPresentationExposeOnlyTruthfulAutomaticStates() {
		#expect(SyncStatus.off.label == "Off")
		#expect(SyncStatus.on.label == "On")
		#expect(SyncStatus.iCloudUnavailable.label == "iCloud unavailable")
		#expect(
			SyncStatus.setupFailed.label == "CloudKit container/setup failure"
		)
		#expect(SyncStatus.off.isError == false)
		#expect(SyncStatus.on.isError == false)
		#expect(SyncStatus.iCloudUnavailable.isError)
		#expect(SyncStatus.setupFailed.isError)

		#expect(SyncSettingsPresentation.title == "Enable iCloud Sync")
		#expect(SyncSettingsPresentation.statusTitle == "Status")
		#expect(!SyncSettingsPresentation.defaultIsEnabled)
		#expect(!SyncSettingsPresentation.caption.isEmpty)
		#expect(SyncSettingsPresentation.showsAutomaticStatus)
		#expect(!SyncSettingsPresentation.showsSynchronizeNow)
		#expect(!SyncSettingsPresentation.showsLastSync)
		#expect(!SyncSettingsPresentation.showsTransferProgress)
		#expect(!SyncSettingsPresentation.showsConflictPrompt)
	}

	@Test func disableStopsTransportAndRecordsChangesForNextEnable()
		async throws
	{
		let store = try StorageFixtures.makeStore()
		try StorageFixtures.seed(store)
		let factory = SyncTestTransportFactory()
		let (model, _) = SyncTestFixtures.makeModel(
			store: store,
			factory: factory
		)
		await model.setEnabled(true)
		await model.setEnabled(false)

		let newID = UUID()
		try store.saveRegister(
			SyncTestFixtures.textRegister(
				id: newID,
				on: StorageFixtures.customBoardID,
				text: "while disabled",
				at: StorageFixtures.timestamp.addingTimeInterval(5)
			)
		)
		try store.deleteRegister(id: StorageFixtures.historyRegisterID)

		await model.setEnabled(true)
		#expect(factory.transports.count == 2)
		let projected = try #require(factory.transports[1].uploads.last)
		#expect(projected.registers.contains { $0.id == newID })
		#expect(
			!projected.registers.contains {
				$0.id == StorageFixtures.historyRegisterID
			}
		)
		#expect(try store.register(id: newID)?.text == "while disabled")
		#expect(
			try store.register(id: StorageFixtures.historyRegisterID) == nil
		)
	}
}
