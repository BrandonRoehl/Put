import Foundation

nonisolated extension RegisterSnapshot {
	/// Lightweight metadata used by App Intents and summary reads, without persisted
	/// snapshot, local image, or file metadata payloads.
	var summaryFieldsOnly: RegisterSnapshot {
		RegisterSnapshot(
			id: id,
			registerBinID: registerBinID,
			kind: kind,
			text: text,
			sourceAppBundleID: sourceAppBundleID,
			sourceAppName: sourceAppName,
			isSyncEligible: isSyncEligible,
			captureTime: captureTime,
			entryTime: entryTime,
			updatedAt: updatedAt
		)
	}
}
