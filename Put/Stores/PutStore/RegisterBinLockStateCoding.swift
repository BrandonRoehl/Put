import Foundation

/// JSON encoding for the device-local locked RegisterBin UUID list.
nonisolated enum RegisterBinLockStateCoding {
	static func decode(_ raw: String?) -> Set<UUID> {
		guard let raw, let data = raw.data(using: .utf8) else { return [] }
		guard let strings = try? JSONDecoder().decode([String].self, from: data)
		else {
			return []
		}
		return Set(strings.compactMap { UUID(uuidString: $0) })
	}

	static func encode(_ ids: Set<UUID>) -> String {
		let strings = ids.map(\.uuidString).sorted()
		guard let data = try? JSONEncoder().encode(strings) else { return "[]" }
		return String(decoding: data, as: UTF8.self)
	}
}
