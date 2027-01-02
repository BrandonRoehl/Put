import Foundation
import Testing

@testable import Put

struct ProjectionRevisionTests {
	@Test
	func committedProjectionSavesAdvanceRevisionWhileReadsAndRollbacksDoNot()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: StorageFixtures.timestamp)
		)
		let initial = store.projectionRevision
		_ = try store.canonicalProjectionSource()
		#expect(store.projectionRevision == initial)

		try store.saveRegister(
			SyncTestFixtures.textRegister(
				text: "first",
				at: StorageFixtures.timestamp
			)
		)
		let afterRegister = store.projectionRevision
		#expect(afterRegister > initial)

		try store.setLaunchAtLogin(false)
		#expect(store.projectionRevision == afterRegister)

		try store.setHistoryCapacity(100)
		let afterCapacity = store.projectionRevision
		#expect(afterCapacity > afterRegister)

		store.injectedSaveFailure = SyncTestError.setupFailed
		#expect(throws: SyncTestError.setupFailed) {
			try store.saveRegister(
				SyncTestFixtures.textRegister(
					text: "rolled back",
					at: StorageFixtures.timestamp.addingTimeInterval(1)
				)
			)
		}
		#expect(store.projectionRevision == afterCapacity)

		try store.saveRegisterBin(
			.clipboardHistory(
				updatedAt: StorageFixtures.timestamp.addingTimeInterval(2)
			)
		)
		let afterBoard = store.projectionRevision
		#expect(afterBoard > afterCapacity)

		try store.deleteRegister(
			id: try #require(try store.registers().first?.id)
		)
		#expect(store.projectionRevision > afterBoard)
	}
}
