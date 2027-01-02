import Foundation
import SwiftData

extension SwiftDataPutStore {
	// MARK: - Projection source

	func canonicalProjectionSource() throws -> CanonicalProjectionSource {
		let supportedKinds = RegisterKind.allCases
			.filter(\.supportsSync)
			.map(\.rawValue)
		let descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in
				register.isSyncEligible
					&& supportedKinds.contains(register.kindRawValue)
					&& register.localPayload == nil
					&& register.localMetadataPayload == nil
			}
		)
		return CanonicalProjectionSource(
			registerBins: try registerBins(),
			registers: try fetchRegisters(descriptor).map {
				RegisterSnapshot(model: $0)
			},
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
