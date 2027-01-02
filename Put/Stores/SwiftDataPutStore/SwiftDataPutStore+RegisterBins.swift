import Foundation
import SwiftData

extension SwiftDataPutStore {
	func saveRegisterBin(_ board: RegisterBinSnapshot) throws {
		if let model = try fetchRegisterBin(id: board.id) {
			apply(board, to: model)
		} else {
			let model = RegisterBin(id: board.id)
			apply(board, to: model)
			context.insert(model)
		}
		try context.save()
		recordProjectionCommit()
	}

	func deleteRegisterBin(id: UUID) throws {
		try deleteCustomRegisterBin(id: id, at: Date())
	}

	func registerBin(id: UUID) throws -> RegisterBinSnapshot? {
		try fetchRegisterBin(id: id).map { RegisterBinSnapshot(model: $0) }
	}

	func registerBins() throws -> [RegisterBinSnapshot] {
		try context.fetch(FetchDescriptor<RegisterBin>())
			.map { RegisterBinSnapshot(model: $0) }
			.sorted { StorageSnapshotSorting.boards($0, $1) }
	}

	@discardableResult
	func createRegisterBin(
		name: String,
		color: RegisterBinPalette,
		at date: Date
	) throws -> RegisterBinSnapshot {
		let existing = try context.fetch(FetchDescriptor<RegisterBin>())
		let nextOrder =
			(existing.filter { !isHistoryBoard($0) }.map(\.orderIndex).max()
				?? 0) + 1
		let model = RegisterBin(
			id: UUID(),
			isClipboardHistory: false,
			name: RegisterBinRules.normalizedName(name)
				?? RegisterBinRules.defaultName,
			colorName: color.rawValue,
			orderIndex: max(1, nextOrder),
			updatedAt: date
		)
		context.insert(model)
		try saveOrRollback()
		return RegisterBinSnapshot(model: model)
	}

	func renameRegisterBin(
		id: UUID,
		to name: String,
		at date: Date
	) throws -> RegisterBinSnapshot? {
		guard let model = try fetchRegisterBin(id: id) else { return nil }
		guard let normalized = RegisterBinRules.normalizedName(name) else {
			return RegisterBinSnapshot(model: model)
		}
		model.name = normalized
		model.updatedAt = date
		try saveOrRollback()
		return RegisterBinSnapshot(model: model)
	}

	@discardableResult
	func recolorRegisterBin(
		id: UUID,
		color: RegisterBinPalette,
		at date: Date
	) throws -> RegisterBinSnapshot? {
		guard let model = try fetchRegisterBin(id: id) else { return nil }
		guard !isHistoryBoard(model) else {
			return RegisterBinSnapshot(model: model)
		}
		model.colorName = color.rawValue
		model.updatedAt = date
		try saveOrRollback()
		return RegisterBinSnapshot(model: model)
	}

	func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws {
		let all = try context.fetch(FetchDescriptor<RegisterBin>())
		let custom = all.filter { !isHistoryBoard($0) }.sorted(
			by: boardModelOrder
		)
		var ordered: [RegisterBin] = []
		var seen = Set<UUID>()
		for id in orderedCustomIDs {
			guard let model = custom.first(where: { $0.id == id }),
				seen.insert(id).inserted
			else {
				continue
			}
			ordered.append(model)
		}
		for model in custom where seen.insert(model.id).inserted {
			ordered.append(model)
		}
		for (index, model) in ordered.enumerated()
		where model.orderIndex != index + 1 {
			model.orderIndex = index + 1
			model.updatedAt = date
		}
		if let history = all.first(where: isHistoryBoard),
			history.orderIndex != 0
		{
			history.orderIndex = 0
		}
		try saveOrRollback()
	}

	func deleteCustomRegisterBin(id: UUID, at date: Date) throws {
		guard let board = try fetchRegisterBin(id: id), !isHistoryBoard(board)
		else {
			return
		}
		let allRegisters = try context.fetch(FetchDescriptor<Register>())
		let modelsByID = Dictionary(
			uniqueKeysWithValues: allRegisters.map { ($0.id, $0) }
		)
		let boardRegisters =
			allRegisters
			.filter { $0.registerBinID == id }
			.map { RegisterSnapshot(model: $0) }
			.sorted { StorageSnapshotSorting.registers($0, $1) }
		let historyLatest =
			allRegisters
			.filter {
				$0.registerBinID == RegisterBinIdentifiers.clipboardHistory
			}
			.compactMap(\.entryTime)
			.max()
		let base = batchEntryBase(
			after: historyLatest,
			count: boardRegisters.count,
			now: date
		)
		for (index, snapshot) in boardRegisters.enumerated() {
			guard let model = modelsByID[snapshot.id] else { continue }
			model.registerBinID = RegisterBinIdentifiers.clipboardHistory
			model.entryTime = base.addingTimeInterval(
				-Double(index) * entryStep
			)
			model.updatedAt = freshUpdatedAt(
				after: model.updatedAt,
				now: date
			)
			model.searchableText = snapshot.searchableText
		}
		let evictedIDs = try evictOverflowingHistory(at: date)
		let remainingBoards = try context.fetch(FetchDescriptor<RegisterBin>())
			.filter { !isHistoryBoard($0) && $0.id != id }
			.sorted(by: boardModelOrder)
		for (index, model) in remainingBoards.enumerated()
		where model.orderIndex != index + 1 {
			model.orderIndex = index + 1
		}
		if let lockSetting = try fetchSetting(
			key: RegisterBinSettingKeys.lockedRegisterBinIDs
		) {
			var locked = RegisterBinLockStateCoding.decode(lockSetting.value)
			if locked.remove(id) != nil {
				lockSetting.value = RegisterBinLockStateCoding.encode(locked)
				lockSetting.updatedAt = date
			}
		}
		context.delete(board)
		try saveOrRollback()
		cleanupImageExports(for: evictedIDs)
	}
}
