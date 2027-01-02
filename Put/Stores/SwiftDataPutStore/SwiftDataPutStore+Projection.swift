import Foundation
import SwiftData

extension SwiftDataPutStore {
	// MARK: - Projection source

	func canonicalProjectionSource() throws -> CanonicalProjectionSource {
		CanonicalProjectionSource(
			registerBins: try registerBins(),
			registers: try registers(),
			historyCapacity: try historyCapacity(),
			historyCapacityUpdatedAt: try fetchSetting(
				key: HistoryCapacity.settingKey
			)?.updatedAt
		)
	}

	func projectionSnapshot() throws -> ProjectionSnapshot {
		try ProjectionSnapshotConversion.convertSynchronously(
			try canonicalProjectionSource()
		)
	}
}
