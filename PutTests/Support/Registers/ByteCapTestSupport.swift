import Foundation

@testable import Put

/// Independent persisted byte total and fixtures used by byte-cap tests.
enum ByteCapTestSupport {
	static func plainTextExpected(
		text: String,
		bundleID: String,
		sourceName: String
	) throws -> (bytes: Int, search: String) {
		let payload = try JSONEncoder().encode(
			PasteboardSnapshot.plainText(text)
		)
		let search = "\(text)\n\(sourceName)"
		let bytes =
			payload.count + text.utf8.count + "text".utf8.count
			+ bundleID.utf8.count + sourceName.utf8.count
			+ search.utf8.count
		return (bytes, search)
	}

	static func totalBytes(
		for register: RegisterSnapshot,
		searchableText: String
	) -> Int {
		let snapshotBytes = register.snapshotPayload?.count ?? 0
		let localBytes = register.localPayload?.count ?? 0
		let textBytes = register.text?.utf8.count ?? 0
		let metadataBytes = register.localMetadataPayload?.count ?? 0
		let managedBytes = register.managedByteCount
		let kindBytes = register.kind.rawValue.utf8.count
		let bundleBytes = register.sourceAppBundleID?.utf8.count ?? 0
		let sourceNameBytes = register.sourceAppName?.utf8.count ?? 0
		return snapshotBytes + localBytes + textBytes + metadataBytes
			+ managedBytes + kindBytes + bundleBytes + sourceNameBytes
			+ searchableText.utf8.count
	}

	static func managedEntries(at root: URL) throws -> [String] {
		let fileManager = FileManager.default
		guard fileManager.fileExists(atPath: root.path) else { return [] }
		return try fileManager.contentsOfDirectory(atPath: root.path)
	}

	static func historyText(
		_ text: String,
		at date: Date
	) -> RegisterSnapshot {
		RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
	}
}
