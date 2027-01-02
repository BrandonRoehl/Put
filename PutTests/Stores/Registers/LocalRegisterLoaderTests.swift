import Foundation
import Testing

@testable import Put

struct LocalRegisterLoaderTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory
	let fixedNow = Date(timeIntervalSince1970: 1_700_001_000)

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	@discardableResult
	func save(
		_ register: RegisterSnapshot,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		try store.saveRegister(register)
		return register
	}
}
