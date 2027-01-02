import Foundation
import Testing

@testable import Put

struct SearchFiltersTests {
	let historyID = RegisterBinIdentifiers.clipboardHistory

	func testCalendar() -> Calendar {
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
		hour: Int = 0,
		minute: Int = 0,
		second: Int = 0
	) -> Date {
		calendar.date(
			from: DateComponents(
				year: year,
				month: month,
				day: day,
				hour: hour,
				minute: minute,
				second: second
			)
		)!
	}

	func register(
		id: UUID = UUID(),
		registerBinID: UUID? = nil,
		kind: RegisterKind = .text,
		text: String? = "Café Link",
		bundleID: String? = nil,
		sourceAppName: String? = nil,
		captureTime: Date? = nil,
		entryTime: Date? = nil
	) -> RegisterSnapshot {
		RegisterSnapshot(
			id: id,
			registerBinID: registerBinID ?? historyID,
			kind: kind,
			text: text,
			sourceAppBundleID: bundleID,
			sourceAppName: sourceAppName,
			isSyncEligible: kind.supportsSync,
			captureTime: captureTime,
			entryTime: entryTime ?? captureTime
		)
	}
}
