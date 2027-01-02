import Foundation
import Testing

@testable import Put

extension GeneralSettingsCapacityTests {
	@Test func destructiveCopyExplainsOldestFirstAndSharedCapacity() {
		let localOnly = HistoryCapacityConfirmation(
			proposedCount: 100,
			committedCount: 1_000,
			localCount: 106,
			syncEnabled: false
		)
		let localMessage = HistoryCapacityCopy.message(for: localOnly)
		#expect(localMessage.contains("oldest 6 Registers on this Mac first"))
		#expect(localMessage.contains("Custom Bins are untouched"))
		#expect(!localMessage.contains("iCloud Sync"))
		#expect(!localMessage.contains("other Macs"))

		let shared = HistoryCapacityConfirmation(
			proposedCount: 100,
			committedCount: 1_000,
			localCount: 106,
			syncEnabled: true
		)
		let sharedMessage = HistoryCapacityCopy.message(for: shared)
		#expect(sharedMessage.contains("oldest 6 Registers on this Mac first"))
		#expect(sharedMessage.contains("History capacity is shared"))
		#expect(sharedMessage.contains("iCloud Sync"))
		#expect(sharedMessage.contains("other Macs"))
		#expect(sharedMessage.contains("oldest sync-eligible Registers"))

		let remoteOnly = HistoryCapacityConfirmation(
			proposedCount: 100,
			committedCount: 1_000,
			localCount: 5,
			syncEnabled: true
		)
		let remoteMessage = HistoryCapacityCopy.message(for: remoteOnly)
		#expect(
			remoteMessage.contains(
				"No Clipboard History Registers are removed on this Mac"
			)
		)
		#expect(remoteMessage.contains("may remove the oldest sync-eligible"))
		#expect(remoteMessage.contains("other Macs"))
		#expect(!remoteMessage.contains("5 Registers"))
	}
}
