import Foundation
import Testing

@testable import Put

extension PutStoreTests {
	@Test
	func preparedWriteStoresExactSearchableTextWithoutDecodingPayloads()
		throws
	{
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory())
		let id = UUID()
		let register = RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Body",
			snapshotPayload: Data("not valid json".utf8),
			isSyncEligible: true,
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp
		)
		try store.saveRegister(
			PreparedRegisterWrite(
				register: register,
				searchableText: "Prepared Only 😀"
			)
		)
		let model = try #require(try store.fetchRegister(id: id))
		#expect(model.searchableText == "Prepared Only 😀")
		#expect(RegisterSnapshot(model: model) == register)

		let fallbackID = UUID()
		let fallback = RegisterSnapshot(
			id: fallbackID,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: "Fallback",
			sourceAppName: "Notes",
			snapshotPayload: try JSONEncoder().encode(
				PasteboardSnapshot.plainText("Fallback")
			),
			isSyncEligible: true,
			captureTime: StorageFixtures.timestamp,
			entryTime: StorageFixtures.timestamp,
			updatedAt: StorageFixtures.timestamp
		)
		try store.saveRegister(fallback)
		let fallbackModel = try #require(
			try store.fetchRegister(id: fallbackID)
		)
		#expect(fallbackModel.searchableText == "Fallback\nNotes")
	}
}
