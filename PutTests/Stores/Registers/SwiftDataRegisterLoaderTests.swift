import AppKit
import CoreGraphics
import Foundation
import SwiftData
import SwiftUI
import Testing

@testable import Put

struct SwiftDataRegisterLoaderTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func save(
		_ register: RegisterSnapshot,
		in store: SwiftDataPutStore
	) throws -> RegisterSnapshot {
		try store.saveRegister(register)
		return register
	}

	func textRegister(
		_ text: String,
		time: TimeInterval,
		sourceApp: String? = nil,
		sourceAppBundleID: String? = nil
	) -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		return RegisterSnapshot(
			id: UUID(),
			registerBinID: historyID,
			kind: .text,
			text: text,
			sourceAppBundleID: sourceAppBundleID,
			sourceAppName: sourceApp,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}
}
