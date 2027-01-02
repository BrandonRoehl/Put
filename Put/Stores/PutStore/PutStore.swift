import Foundation
import SwiftData

enum PutStoreError: Error, Equatable {
	case invalidHistoryCapacity(Int)
	case registerBinNotFound(UUID)
	case registerNotFound(UUID)
}

/// Canonical local store seam. Capture and UI code write here, never to the projection.
protocol PutStore: AnyObject {
	func saveRegisterBin(_ board: RegisterBinSnapshot) throws
	/// Deletes a custom RegisterBin safely, moving its Registers back to Clipboard History.
	func deleteRegisterBin(id: UUID) throws
	func registerBin(id: UUID) throws -> RegisterBinSnapshot?
	func registerBins() throws -> [RegisterBinSnapshot]

	@discardableResult
	func createRegisterBin(
		name: String,
		color: RegisterBinPalette,
		at date: Date
	) throws -> RegisterBinSnapshot
	func renameRegisterBin(id: UUID, to name: String, at date: Date) throws
		-> RegisterBinSnapshot?
	@discardableResult
	func recolorRegisterBin(
		id: UUID,
		color: RegisterBinPalette,
		at date: Date
	) throws -> RegisterBinSnapshot?
	func reorderRegisterBins(_ orderedCustomIDs: [UUID], at date: Date) throws
	func deleteCustomRegisterBin(id: UUID, at date: Date) throws

	func saveRegister(_ register: RegisterSnapshot) throws
	func saveRegister(_ prepared: PreparedRegisterWrite) throws
	func deleteRegister(id: UUID) throws
	/// Deletes every existing Register for the given IDs in one save-or-rollback.
	@discardableResult
	func deleteRegisters(ids: [UUID], accessible: Set<UUID>) throws -> Set<UUID>
	func register(id: UUID) throws -> RegisterSnapshot?
	func registers() throws -> [RegisterSnapshot]
	func moveRegister(
		id: UUID,
		toRegisterBin destinationID: UUID,
		at date: Date
	) throws -> RegisterSnapshot?
	func moveRegisters(
		ids: [UUID],
		toRegisterBin destinationID: UUID,
		at date: Date,
		accessible: Set<UUID>
	) throws -> [UUID]
	/// Refreshes a Register's entry time in its current RegisterBin so it enters at the front.
	func refreshEntryTime(
		id: UUID,
		at date: Date
	) throws -> RegisterSnapshot?

	func setSetting(_ value: String, forKey key: String) throws
	func setting(forKey key: String) throws -> String?
	/// Persists both Rules toggles and the excluded apps list atomically.
	func setRulesSettings(_ settings: RulesSettings) throws
	func setHistoryCapacity(_ count: Int) throws
	func historyCapacity() throws -> Int

	/// Only sync-eligible records and history capacity enter this snapshot.
	func projectionSnapshot() throws -> ProjectionSnapshot

	/// Committed revision of projection-affecting canonical state.
	var projectionRevision: UInt64 { get }

	/// MainActor materialization of immutable canonical values for off-MainActor projection.
	func canonicalProjectionSource() throws -> CanonicalProjectionSource

	/// Idempotent remote application by stable ID, without capture rules or content dedupe.
	func applyRemoteRegisterBin(_ board: RegisterBinSnapshot) throws
	func applyRemoteRegister(_ register: ProjectedRegisterSnapshot) throws
	func applyRemoteHistoryCapacity(_ count: Int, updatedAt: Date?) throws
	func applyRemote(_ snapshot: ProjectionSnapshot) throws

	/// Newest-entered Clipboard History Register used for consecutive duplicate coalescing.
	func newestClipboardHistoryRegister() throws -> RegisterSnapshot?
	/// Clipboard History Registers ordered newest-entered first.
	func clipboardHistoryRegisters() throws -> [RegisterSnapshot]
	/// Evicts oldest-entered Clipboard History Registers beyond history capacity.
	func trimClipboardHistory() throws
	@discardableResult
	func trimClipboardHistory(at date: Date) throws -> [UUID]

	/// Deletes every Register in Clipboard History while leaving custom RegisterBins untouched.
	/// Canonical deletions are the seam for #13 to propagate sync-eligible removals; local-only
	/// Registers on other devices stay untouched until sync merges remote state.
	@discardableResult
	func clearClipboardHistory() throws -> Int

	/// Number of Registers owned by one RegisterBin.
	func registerCount(onRegisterBin boardID: UUID) throws -> Int

	/// Reads committed preview fields for accessible RegisterBins, without payloads.
	func registerMatches(_ request: RegisterSearchRequest) async throws
		-> [RegisterSnapshot]

	/// Reads requested stable Register IDs owned by accessible RegisterBins.
	///
	/// Summary reads must not load binary payloads. A payload read is bounded to
	/// rows whose entity summary needs rich-text or file-name fallback data.
	func registers(
		for ids: [UUID],
		accessibleBoardIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot]
}

extension PutStore {
	/// Fallback for test doubles without a bulk read. Production `SwiftDataPutStore`
	/// implements the protocol requirement with an actor-owned batched fetch.
	func registers(
		for ids: [UUID],
		accessibleBoardIDs: Set<UUID>,
		includingSummaryPayloads: Bool
	) async throws -> [RegisterSnapshot] {
		try Task.checkCancellation()
		let requestedIDs = Set(ids)
		guard !requestedIDs.isEmpty, !accessibleBoardIDs.isEmpty else {
			return []
		}
		let rows = try registers().filter { register in
			guard let owner = register.registerBinID else { return false }
			return requestedIDs.contains(register.id)
				&& accessibleBoardIDs.contains(owner)
		}
		return includingSummaryPayloads
			? rows : rows.map(\.summaryFieldsOnly)
	}

	/// Correct fallback for unprepared callers; production admission passes an
	/// already prepared write so admission and persistence share one derived value.
	func saveRegister(_ prepared: PreparedRegisterWrite) throws {
		try saveRegister(prepared.register)
	}

	func newestClipboardHistoryRegister() throws -> RegisterSnapshot? {
		try clipboardHistoryRegisters().first
	}

	func clipboardHistoryRegisters() throws -> [RegisterSnapshot] {
		try registers(onRegisterBin: RegisterBinIdentifiers.clipboardHistory)
	}

	func trimClipboardHistory() throws {
		_ = try trimClipboardHistory(at: Date())
	}

	func trimClipboardHistory(at date: Date) throws -> [UUID] {
		let capacity = max(0, try historyCapacity())
		let history = try clipboardHistoryRegisters()
		guard history.count > capacity else { return [] }
		let evicted = Array(history.dropFirst(capacity))
		for register in evicted {
			try deleteRegister(id: register.id)
		}
		return evicted.map(\.id)
	}

	/// Default implementation for stores that do not provide a bulk delete.
	@discardableResult
	func clearClipboardHistory() throws -> Int {
		let history = try clipboardHistoryRegisters()
		for register in history {
			try deleteRegister(id: register.id)
		}
		return history.count
	}

	func renameRegisterBin(id: UUID, to name: String) throws
		-> RegisterBinSnapshot?
	{
		try renameRegisterBin(id: id, to: name, at: Date())
	}

	func recolorRegisterBin(id: UUID, color: RegisterBinPalette) throws
		-> RegisterBinSnapshot?
	{
		try recolorRegisterBin(id: id, color: color, at: Date())
	}

	func deleteCustomRegisterBin(id: UUID) throws {
		try deleteCustomRegisterBin(id: id, at: Date())
	}

	func moveRegister(
		id: UUID,
		toRegisterBin destinationID: UUID
	) throws -> RegisterSnapshot? {
		try moveRegister(id: id, toRegisterBin: destinationID, at: Date())
	}
}
