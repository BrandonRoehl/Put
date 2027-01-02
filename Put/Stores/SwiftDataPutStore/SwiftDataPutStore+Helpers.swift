import Foundation
import SwiftData

extension SwiftDataPutStore {
	func fetchRegisterBin(id: UUID) throws -> RegisterBin? {
		let descriptor = FetchDescriptor<RegisterBin>(
			predicate: #Predicate { $0.id == id }
		)
		return try context.fetch(descriptor).first
	}

	func fetchRegister(id: UUID) throws -> Register? {
		let descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { $0.id == id }
		)
		return try fetchRegisters(descriptor).first
	}

	func fetchSetting(key: String) throws -> AppSetting? {
		let descriptor = FetchDescriptor<AppSetting>(
			predicate: #Predicate { $0.key == key }
		)
		return try context.fetch(descriptor).first
	}

	/// Stages the canonical history-capacity setting without saving.
	func stageHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
		if let model = try fetchSetting(key: HistoryCapacity.settingKey) {
			model.value = String(count)
			model.updatedAt = updatedAt
		} else {
			context.insert(
				AppSetting(
					key: HistoryCapacity.settingKey,
					value: String(count),
					updatedAt: updatedAt
				)
			)
		}
	}

	func apply(_ board: RegisterBinSnapshot, to model: RegisterBin) {
		model.isClipboardHistory = board.isClipboardHistory
		model.name = board.name
		model.colorName = board.colorName
		model.orderIndex = board.orderIndex
		model.updatedAt = board.updatedAt
	}

	func apply(
		_ register: RegisterSnapshot,
		searchableText: String,
		to model: Register
	) {
		model.registerBinID = register.registerBinID
		model.kindRawValue = register.kind.rawValue
		model.text = register.text
		model.sourceAppBundleID = register.sourceAppBundleID
		model.sourceAppName = register.sourceAppName
		model.snapshotPayload = register.snapshotPayload
		model.localPayload = register.localPayload
		model.localMetadataPayload = register.localMetadataPayload
		model.searchableText = searchableText
		model.isSyncEligible = register.isSyncEligible
		model.captureTime = register.captureTime
		model.entryTime = register.entryTime
		model.updatedAt = register.updatedAt
	}

	func apply(_ prepared: PreparedRegisterWrite, to model: Register) {
		apply(
			prepared.register,
			searchableText: prepared.searchableText,
			to: model
		)
	}

	/// Fallback for existing unprepared callers; derives Search text once.
	func apply(_ register: RegisterSnapshot, to model: Register) {
		apply(register, searchableText: register.searchableText, to: model)
	}
}

extension SwiftDataPutStore {
	var entryStep: TimeInterval { 0.001 }

	func saveOrRollback(recordsProjectionCommit: Bool = true) throws {
		saveObserver?()
		do {
			if let injectedSaveFailure {
				self.injectedSaveFailure = nil
				throw injectedSaveFailure
			}
			try context.save()
			if recordsProjectionCommit {
				recordProjectionCommit()
			}
		} catch {
			context.rollback()
			throw error
		}
	}

	func isHistoryBoard(_ model: RegisterBin) -> Bool {
		model.isClipboardHistory
			|| model.id == RegisterBinIdentifiers.clipboardHistory
	}

	func freshEntryBase(after latest: Date?, now: Date) -> Date {
		batchEntryBase(after: latest, count: 1, now: now)
	}

	/// Reserves a strictly descending block of entry times for a nonempty batch.
	func batchEntryBase(after latest: Date?, count: Int, now: Date) -> Date {
		guard let latest, count > 0 else { return now }
		return max(now, latest.addingTimeInterval(Double(count) * entryStep))
	}

	/// Keeps `updatedAt` ahead of its previous value even when the device clock is behind,
	/// so sync still sees the change.
	func freshUpdatedAt(after previous: Date?, now: Date) -> Date {
		guard let previous else { return now }
		return max(now, previous.addingTimeInterval(entryStep))
	}

	/// Latest entry time among other Registers on a RegisterBin, without loading the whole board.
	func latestOtherEntryTime(
		onRegisterBin boardID: UUID?,
		excluding excludedIDs: [UUID]
	) throws
		-> Date?
	{
		var descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in
				register.registerBinID == boardID
					&& !excludedIDs.contains(register.id)
			},
			sortBy: [SortDescriptor(\.entryTime, order: .reverse)]
		)
		descriptor.fetchLimit = 1
		return try context.fetch(descriptor).first?.entryTime
	}

	func boardModelOrder(_ lhs: RegisterBin, _ rhs: RegisterBin) -> Bool {
		if lhs.orderIndex != rhs.orderIndex {
			return lhs.orderIndex < rhs.orderIndex
		}
		return lhs.id.uuidString < rhs.id.uuidString
	}

	func evictOverflowingHistory(at date: Date, capacity: Int? = nil) throws
		-> [UUID]
	{
		let limit: Int
		if let capacity {
			limit = max(0, capacity)
		} else {
			limit = max(0, try historyCapacity())
		}
		let historyID = RegisterBinIdentifiers.clipboardHistory
		var countDescriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in
				register.registerBinID == historyID
			}
		)
		countDescriptor.includePendingChanges = true
		let historyCount = try context.fetchCount(countDescriptor)
		guard historyCount > limit else { return [] }

		var descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in
				register.registerBinID == historyID
			},
			sortBy: [
				SortDescriptor(\.entryTime, order: .forward),
				SortDescriptor(\.id, order: .reverse),
			]
		)
		descriptor.includePendingChanges = true
		descriptor.fetchLimit = historyCount - limit
		let evicted = try fetchRegisters(descriptor)
		let evictedIDs = evicted.map(\.id)
		for model in evicted {
			context.delete(model)
		}
		return evictedIDs
	}
}
