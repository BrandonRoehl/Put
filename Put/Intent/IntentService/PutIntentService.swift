import Foundation

/// Access and mutations stay on MainActor. Search reads committed values
/// off actor and validates the accessible scope again after suspension.
@MainActor
final class PutIntentService {
	nonisolated static let defaultSearchLimit = 10
	nonisolated static let maximumSearchLimit = 50

	let store: any PutStore
	let access: any RegisterBinAccessProviding
	let now: () -> Date
	let byteCap: Int
	/// Called after a successful intent mutation so shared app refresh hooks run.
	var onStoreMutated: (() -> Void)?

	init(
		store: any PutStore,
		access: any RegisterBinAccessProviding =
			LockedRegisterBinAccessProvider(),
		byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
		now: @escaping () -> Date = { Date() }
	) {
		self.store = store
		self.access = access
		self.now = now
		self.byteCap = byteCap
	}

	/// Runs shared refresh hooks after a successful intent mutation.
	func notifyStoreMutated() {
		onStoreMutated?()
	}

	/// Accessible RegisterBins in RegisterBin order.
	func accessibleRegisterBins() throws -> [RegisterBinSnapshot] {
		do {
			return try access.accessibleRegisterBins(in: store)
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
	}

	/// Resolves one accessible RegisterBin, distinguishing missing from locked.
	func accessibleRegisterBin(id: UUID) throws -> RegisterBinSnapshot {
		do {
			guard let board = try store.registerBin(id: id) else {
				throw PutIntentError.registerBinNotFound(id)
			}
			guard try access.isRegisterBinAccessible(id, in: store) else {
				throw PutIntentError.registerBinInaccessible(id)
			}
			return board
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
	}

	/// Resolves an accessible Register by stable ID; locked RegisterBins are excluded.
	func accessibleRegister(id: UUID) throws -> RegisterSnapshot? {
		do {
			guard let register = try store.register(id: id) else { return nil }
			guard let ownerID = register.registerBinID,
				try access.isRegisterBinAccessible(ownerID, in: store)
			else {
				return nil
			}
			return register
		} catch is CancellationError {
			throw CancellationError()
		} catch let error as PutIntentError {
			throw error
		} catch {
			throw PutIntentError.storageFailure
		}
	}
}
