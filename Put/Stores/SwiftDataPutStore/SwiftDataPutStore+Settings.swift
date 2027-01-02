import Foundation
import SwiftData

extension SwiftDataPutStore {
	func setSetting(_ value: String, forKey key: String) throws {
		if let model = try fetchSetting(key: key) {
			model.value = value
			model.updatedAt = Date()
		} else {
			context.insert(
				AppSetting(key: key, value: value, updatedAt: Date())
			)
		}
		try context.save()
		if key == HistoryCapacity.settingKey {
			recordProjectionCommit()
		}
	}

	func setting(forKey key: String) throws -> String? {
		try fetchSetting(key: key)?.value
	}

	func setHistoryCapacity(_ count: Int) throws {
		guard HistoryCapacity.allowedCounts.contains(count) else {
			throw PutStoreError.invalidHistoryCapacity(count)
		}
		let now = Date()
		let evictedIDs: [UUID]
		do {
			try stageHistoryCapacity(count, updatedAt: now)
			evictedIDs = try evictOverflowingHistory(at: now, capacity: count)
		} catch {
			context.rollback()
			throw error
		}
		try saveOrRollback()
		cleanupImageExports(for: evictedIDs)
	}

	func historyCapacity() throws -> Int {
		guard let raw = try setting(forKey: HistoryCapacity.settingKey),
			let count = Int(raw)
		else {
			return HistoryCapacity.defaultCount
		}
		return count
	}
}
