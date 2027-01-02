import Foundation
import SwiftData

extension SwiftDataRegisterSearch {
	/// Migrates one bounded batch in a fresh context and saves only that batch.
	func migrateNextBackfillBatch() throws -> [UUID] {
		try Task.checkCancellation()
		let context = ModelContext(container)
		var descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in register.searchableText == nil }
		)
		descriptor.fetchLimit = backfillBatchSize
		descriptor.propertiesToFetch = [
			\.id, \.text, \.sourceAppName, \.snapshotPayload,
			\.localMetadataPayload,
		]
		let models = try context.fetch(descriptor)
		fetchObserver?(
			RegisterFetchObservation(
				purpose: .backfillBatch,
				properties: [
					"id", "text", "sourceAppName", "snapshotPayload",
					"localMetadataPayload",
				],
				fetchLimit: backfillBatchSize,
				resultCount: models.count
			)
		)
		try Task.checkCancellation()
		guard !models.isEmpty else { return [] }

		var migratedIDs: [UUID] = []
		migratedIDs.reserveCapacity(models.count)
		for (index, model) in models.enumerated() {
			if index % 64 == 0 {
				try Task.checkCancellation()
			}
			let snapshot = RegisterSnapshot(
				id: model.id,
				registerBinID: nil,
				kind: .text,
				text: model.text,
				sourceAppName: model.sourceAppName,
				snapshotPayload: model.snapshotPayload,
				localMetadataPayload: model.localMetadataPayload
			)
			let capturedSnapshot = snapshot.capturedSnapshot
			let localMetadata = snapshot.localMetadata
			model.searchableText = snapshot.searchableText(
				capturedSnapshot: capturedSnapshot,
				localMetadata: localMetadata
			)
			migratedIDs.append(model.id)
		}
		try Task.checkCancellation()
		try context.save()
		try Task.checkCancellation()
		return migratedIDs
	}

	func countLegacyRegisters() throws -> Int {
		try Task.checkCancellation()
		let context = ModelContext(container)
		let descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in register.searchableText == nil }
		)
		let count = try context.fetchCount(descriptor)
		try Task.checkCancellation()
		return count
	}

	func hasCompletionMarker() throws -> Bool {
		try Task.checkCancellation()
		let context = ModelContext(container)
		let key = SearchTextBackfillSettingKeys.completed
		let descriptor = FetchDescriptor<AppSetting>(
			predicate: #Predicate { setting in setting.key == key }
		)
		return try !context.fetch(descriptor).isEmpty
	}

	func writeCompletionMarker() throws {
		try Task.checkCancellation()
		let context = ModelContext(container)
		let key = SearchTextBackfillSettingKeys.completed
		let descriptor = FetchDescriptor<AppSetting>(
			predicate: #Predicate { setting in setting.key == key }
		)
		if let existing = try context.fetch(descriptor).first {
			existing.value = "1"
			existing.updatedAt = Date()
		} else {
			context.insert(AppSetting(key: key, value: "1", updatedAt: Date()))
		}
		try context.save()
	}
}
