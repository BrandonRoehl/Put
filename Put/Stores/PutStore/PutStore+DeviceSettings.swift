import Foundation

extension PutStore {
	/// Device-local only; never part of the CloudKit projection.
	func lastViewedRegisterBinID() throws -> UUID? {
		guard
			let raw = try setting(
				forKey: RegisterBinSettingKeys.lastViewedRegisterBinID
			)
		else {
			return nil
		}
		return UUID(uuidString: raw)
	}

	func setLastViewedRegisterBinID(_ id: UUID?) throws {
		try setSetting(
			id?.uuidString ?? "",
			forKey: RegisterBinSettingKeys.lastViewedRegisterBinID
		)
	}

	/// Device-local locked RegisterBin UUIDs; never part of canonical RegisterBin snapshots
	/// or the CloudKit projection. Unknown/malformed entries are ignored.
	func lockedRegisterBinIDs() throws -> Set<UUID> {
		RegisterBinLockStateCoding.decode(
			try setting(forKey: RegisterBinSettingKeys.lockedRegisterBinIDs)
		)
	}

	func setLockedRegisterBinIDs(_ ids: Set<UUID>) throws {
		try setSetting(
			RegisterBinLockStateCoding.encode(ids),
			forKey: RegisterBinSettingKeys.lockedRegisterBinIDs
		)
	}

	func isRegisterBinLocked(_ id: UUID) throws -> Bool {
		try lockedRegisterBinIDs().contains(id)
	}

	func addLockedRegisterBinID(_ id: UUID) throws {
		var locked = try lockedRegisterBinIDs()
		locked.insert(id)
		try setLockedRegisterBinIDs(locked)
	}

	func removeLockedRegisterBinID(_ id: UUID) throws {
		var locked = try lockedRegisterBinIDs()
		guard locked.remove(id) != nil else { return }
		try setLockedRegisterBinIDs(locked)
	}

	/// Device-local Direct Paste toggle; defaults ON in supported builds.
	func directPasteEnabled() throws -> Bool {
		guard let raw = try setting(forKey: DirectPasteSettings.settingKey)
		else {
			return DirectPasteSettings.defaultEnabled
		}
		switch raw.lowercased() {
		case "true", "1", "yes":
			return true
		case "false", "0", "no":
			return false
		default:
			return DirectPasteSettings.defaultEnabled
		}
	}

	func setDirectPasteEnabled(_ enabled: Bool) throws {
		try setSetting(
			enabled ? "true" : "false",
			forKey: DirectPasteSettings.settingKey
		)
	}

	func registers(onRegisterBin boardID: UUID) throws -> [RegisterSnapshot] {
		try registers().filter { $0.registerBinID == boardID }
	}
}
