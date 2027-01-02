import Foundation
import SwiftData

extension SwiftDataPutStore {
	func deleteRegister(id: UUID) throws {
		_ = try removeRegisters(try mutationModels(ids: [id], accessible: nil))
	}

	/// Resolve ownership once, before touching any model. Single-Register
	/// storage operations have already applied their caller's access policy.
	func mutationModels(ids: [UUID], accessible: Set<UUID>?) throws
		-> [Register]
	{
		guard !ids.isEmpty else { return [] }
		let descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in ids.contains(register.id) }
		)
		let models = try fetchRegisters(descriptor)
		if let accessible {
			for model in models {
				if let owner = model.registerBinID, !accessible.contains(owner)
				{
					throw RegisterBinAccessError.inaccessibleRegisterBin(owner)
				}
			}
		}
		return models
	}

	@discardableResult
	func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID>
	{
		try removeRegisters(
			try mutationModels(ids: ids, accessible: accessible)
		)
	}

	private func removeRegisters(_ models: [Register]) throws -> Set<UUID> {
		guard !models.isEmpty else { return [] }
		let registerIDs = models.map(\.id)
		for model in models {
			context.delete(model)
		}
		try saveOrRollback()
		cleanupImageExports(for: registerIDs)
		return Set(registerIDs)
	}

	func register(id: UUID) throws -> RegisterSnapshot? {
		try fetchRegister(id: id).map { RegisterSnapshot(model: $0) }
	}

	func registers() throws -> [RegisterSnapshot] {
		try context.fetch(FetchDescriptor<Register>())
			.map { RegisterSnapshot(model: $0) }
			.sorted { StorageSnapshotSorting.registers($0, $1) }
	}

	func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
		let historyID = RegisterBinIdentifiers.clipboardHistory
		var descriptor = FetchDescriptor<Register>(
			predicate: #Predicate { register in
				register.registerBinID == historyID
			},
			sortBy: [
				SortDescriptor(\.entryTime, order: .reverse),
				SortDescriptor(\.id, order: .forward),
			]
		)
		descriptor.fetchLimit = 1
		return try context.fetch(descriptor).first.map {
			RegisterSnapshot(model: $0)
		}
	}

	func saveRegister(_ register: RegisterSnapshot) throws {
		try saveRegister(
			PreparedRegisterWrite(
				register: register,
				searchableText: register.searchableText
			)
		)
	}

	func saveRegister(_ prepared: PreparedRegisterWrite) throws {
		var normalized = prepared.register
		let ownerID = try validatedOwnerID(prepared.register.registerBinID)
		normalized.registerBinID = ownerID
		let evictedIDs: [UUID]
		do {
			let target: Register
			if let model = try fetchRegister(id: normalized.id) {
				target = model
			} else {
				target = Register(id: normalized.id)
				context.insert(target)
			}
			let normalizedWrite = PreparedRegisterWrite(
				register: normalized,
				searchableText: prepared.searchableText
			)
			apply(normalizedWrite, to: target)
			evictedIDs = try evictOverflowingHistory(at: Date())
		} catch {
			context.rollback()
			throw error
		}
		try saveOrRollback()
		cleanupImageExports(for: evictedIDs)
	}

	/// Normalizes a nil owner to Clipboard History only when that RegisterBin exists.
	func validatedOwnerID(_ ownerID: UUID?) throws -> UUID {
		guard let ownerID else {
			let historyID = RegisterBinIdentifiers.clipboardHistory
			try requireRegisterBinExists(historyID)
			return historyID
		}
		try requireRegisterBinExists(ownerID)
		return ownerID
	}

	func requireRegisterBinExists(_ id: UUID) throws {
		guard try fetchRegisterBin(id: id) != nil else {
			throw PutStoreError.registerBinNotFound(id)
		}
	}
}
