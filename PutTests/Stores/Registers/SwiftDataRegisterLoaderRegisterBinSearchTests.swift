import Foundation
import Testing

@testable import Put

struct SwiftDataRegisterLoaderRegisterBinSearchTests {
	let base = CaptureTestSupport.baseTime
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func textRegister(
		_ text: String,
		id: UUID = UUID(),
		boardID: UUID,
		time: TimeInterval
	) -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		return RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}

	// MARK: - Kind, Source app, and capture date filters

	func filterCalendar() -> Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
		calendar.locale = Locale(identifier: "en_US_POSIX")
		return calendar
	}

	func localDate(
		_ calendar: Calendar,
		year: Int,
		month: Int,
		day: Int,
		hour: Int = 0
	) -> Date {
		calendar.date(
			from: DateComponents(year: year, month: month, day: day, hour: hour)
		)!
	}

	func filteredRegister(
		_ text: String,
		kind: RegisterKind = .text,
		boardID: UUID,
		bundleID: String? = nil,
		sourceAppName: String? = nil,
		captureTime: Date? = nil,
		entryTime: Date? = nil,
		id: UUID = UUID()
	) -> RegisterSnapshot {
		RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: kind,
			text: text,
			sourceAppBundleID: bundleID,
			sourceAppName: sourceAppName,
			isSyncEligible: kind.supportsSync,
			captureTime: captureTime,
			entryTime: entryTime ?? captureTime,
			updatedAt: entryTime ?? captureTime
		)
	}
}
