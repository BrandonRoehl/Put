import Foundation
import Testing

@testable import Put

struct SyncEligibilityTests {
	@Test
	func registerBinsAndEligibleRegisterKindsProjectWithOwnershipAndTimestamps()
		throws
	{
		let store = try StorageFixtures.makeStore()
		let base = StorageFixtures.timestamp
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		let custom = try store.createRegisterBin(
			name: "Work",
			color: .blue,
			at: base
		)
		try store.recolorRegisterBin(
			id: custom.id,
			color: .purple,
			at: base.addingTimeInterval(1)
		)

		let text = SyncTestFixtures.textRegister(text: "text", at: base)
		let rich = RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .richText,
			text: "rich",
			isSyncEligible: true,
			captureTime: base,
			entryTime: base.addingTimeInterval(1),
			updatedAt: base.addingTimeInterval(1)
		)
		let link = RegisterSnapshot(
			id: UUID(),
			registerBinID: custom.id,
			kind: .link,
			text: "https://example.com",
			isSyncEligible: true,
			captureTime: base.addingTimeInterval(2),
			entryTime: base.addingTimeInterval(2),
			updatedAt: base.addingTimeInterval(2)
		)
		try store.saveRegister(text)
		try store.saveRegister(rich)
		try store.saveRegister(link)
		try store.setHistoryCapacity(10_000)

		let snapshot = try store.projectionSnapshot()
		#expect(
			snapshot.registerBins.map(\.id) == [
				RegisterBinIdentifiers.clipboardHistory, custom.id,
			]
		)
		let projectedBoard = try #require(
			snapshot.registerBins.first { $0.id == custom.id }
		)
		#expect(projectedBoard.name == "Work")
		#expect(projectedBoard.colorName == RegisterBinPalette.purple.rawValue)
		#expect(projectedBoard.orderIndex == 1)
		#expect(projectedBoard.updatedAt == base.addingTimeInterval(1))
		#expect(
			Set(snapshot.registers.map(\.id)) == [text.id, rich.id, link.id]
		)
		#expect(
			snapshot.registers.first { $0.id == link.id }?.registerBinID
				== custom.id
		)
		#expect(
			snapshot.registers.first { $0.id == rich.id }?.entryTime
				== base.addingTimeInterval(1)
		)
		#expect(
			snapshot.registers.first { $0.id == link.id }?.captureTime
				== base.addingTimeInterval(2)
		)
		#expect(snapshot.historyCapacity == 10_000)
	}
}
