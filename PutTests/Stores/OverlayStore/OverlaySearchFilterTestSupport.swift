import Foundation

@testable import Put

extension OverlaySearchFilterTests {
	final class LockedRegisterBinAccessProvider: RegisterBinAccessProviding {
		var lockedIDs: Set<UUID>

		init(lockedIDs: Set<UUID> = []) {
			self.lockedIDs = lockedIDs
		}

		func accessibleRegisterBins(in store: any PutStore) throws
			-> [RegisterBinSnapshot]
		{
			try store.registerBins().filter { !lockedIDs.contains($0.id) }
		}

		func isRegisterBinAccessible(_ id: UUID, in store: any PutStore) throws
			-> Bool
		{
			guard !lockedIDs.contains(id) else { return false }
			return try store.registerBin(id: id) != nil
		}
	}
}
