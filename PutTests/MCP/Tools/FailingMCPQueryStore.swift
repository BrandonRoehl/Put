import Foundation

@testable import Put

@MainActor
final class FailingMCPQueryStore: PutStore {
	let base: any PutStore

	init(base: any PutStore) {
		self.base = base
	}

	func saveRegisterBin(_ board: RegisterBinSnapshot) throws {
		try base.saveRegisterBin(board)
	}
	func deleteRegisterBin(id: UUID) throws {
		try base.deleteRegisterBin(id: id)
	}
	func registerBin(id: UUID) throws -> RegisterBinSnapshot? {
		try base.registerBin(id: id)
	}
	func registerBins() throws -> [RegisterBinSnapshot] {
		throw PutStoreError.registerBinNotFound(UUID())
	}
	func createRegisterBin(
		name: String,
		color: RegisterBinPalette,
		at date: Date
	) throws
		-> RegisterBinSnapshot
	{ try base.createRegisterBin(name: name, color: color, at: date) }
	func renameRegisterBin(id: UUID, to name: String, at date: Date) throws
		-> RegisterBinSnapshot?
	{ try base.renameRegisterBin(id: id, to: name, at: date) }
	func recolorRegisterBin(id: UUID, color: RegisterBinPalette, at date: Date)
		throws
		-> RegisterBinSnapshot?
	{ try base.recolorRegisterBin(id: id, color: color, at: date) }
	func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws {
		try base.reorderRegisterBins(orderedCustomIDs, at: date)
	}
	func deleteCustomRegisterBin(id: UUID, at date: Date) throws {
		try base.deleteCustomRegisterBin(id: id, at: date)
	}
	func saveRegister(_ register: RegisterSnapshot) throws {
		try base.saveRegister(register)
	}
	func saveRegister(_ prepared: PreparedRegisterWrite) throws {
		try base.saveRegister(prepared)
	}
	func deleteRegister(id: UUID) throws { try base.deleteRegister(id: id) }
	@discardableResult
	func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID>
	{ try base.deleteRegisters(ids: ids, accessible: accessible) }
	func register(id: UUID) throws -> RegisterSnapshot? {
		try base.register(id: id)
	}
	func registers() throws -> [RegisterSnapshot] { try base.registers() }
	func moveRegister(
		id: UUID,
		toRegisterBin destinationID: UUID,
		at date: Date
	) throws
		-> RegisterSnapshot?
	{ try base.moveRegister(id: id, toRegisterBin: destinationID, at: date) }
	func moveRegisters(
		ids: [UUID],
		toRegisterBin destinationID: UUID,
		at date: Date,
		accessible: Set<UUID>
	) throws
		-> [UUID]
	{
		try base.moveRegisters(
			ids: ids,
			toRegisterBin: destinationID,
			at: date,
			accessible: accessible
		)
	}
	func refreshEntryTime(id: UUID, at date: Date) throws -> RegisterSnapshot? {
		try base.refreshEntryTime(id: id, at: date)
	}
	func setSetting(_ value: String, forKey key: String) throws {
		try base.setSetting(value, forKey: key)
	}
	func setting(forKey key: String) throws -> String? {
		try base.setting(forKey: key)
	}
	func setHistoryCapacity(_ count: Int) throws {
		try base.setHistoryCapacity(count)
	}
	func historyCapacity() throws -> Int { try base.historyCapacity() }
	func projectionSnapshot() throws -> ProjectionSnapshot {
		try base.projectionSnapshot()
	}
	var projectionRevision: UInt64 { base.projectionRevision }
	func canonicalProjectionSource() throws -> CanonicalProjectionSource {
		try base.canonicalProjectionSource()
	}
	func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws {
		try base.applyRemoteRegisterBin(board)
	}
	func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws {
		try base.applyRemoteRegister(register)
	}
	func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws {
		try base.applyRemoteHistoryCapacity(count, updatedAt: updatedAt)
	}
	func applyRemote(_ snapshot: ProjectionSnapshot) throws {
		try base.applyRemote(snapshot)
	}
	func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
		try base.newestClipboardHistoryRegister()
	}
	func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
		try base.clipboardHistoryRegisters()
	}
	func trimClipboardHistory() throws { try base.trimClipboardHistory() }
	func trimClipboardHistory(at date: Date) throws -> [UUID] {
		try base.trimClipboardHistory(at: date)
	}
	func clearClipboardHistory() throws -> Int {
		try base.clearClipboardHistory()
	}
	func registerCount(onRegisterBin boardID: UUID) throws -> Int {
		throw PutStoreError.registerBinNotFound(boardID)
	}
	func registerMatches(_ request: RegisterSearchRequest) async throws
		-> [RegisterSnapshot]
	{
		throw PutStoreError.registerNotFound(UUID())
	}
}
