import Foundation

extension RegisterDragPayload {
	var isSingleRegister: Bool {
		if case .registers(let ids) = internalPayload.kind {
			return ids.count == 1
		}
		if case .register = internalPayload.kind { return true }
		return false
	}

	var singleItem: PasteboardItemSnapshot? {
		guard isSingleRegister, let snapshot = register.capturedSnapshot,
			snapshot.items.count == 1
		else {
			return nil
		}
		return snapshot.items[0]
	}

	func richTextData(for types: [String]) -> Data? {
		guard register.kind == .richText,
			register.localMetadata?.files.isEmpty != false
		else { return nil }
		return singleItem?.data(forTypes: types)
	}

	var externalTextData: Data? {
		guard isSingleRegister,
			register.kind == .text || register.kind == .richText,
			register.localMetadata?.files.isEmpty != false
		else { return nil }
		if let snapshot = register.capturedSnapshot {
			guard snapshot.items.count == 1 else { return nil }
			guard let text = snapshot.items[0].plainTextRepresentationString
			else { return nil }
			return Data(text.utf8)
		}
		guard register.snapshotPayload == nil, let text = register.text else {
			return nil
		}
		return Data(text.utf8)
	}

	var supportsExternalFile: Bool {
		if register.kind == .image { return provider.imageExporter != nil }
		guard register.kind == .files, let item = singleItem else {
			return false
		}
		return item.fileURLs.count == 1
			&& (register.localMetadata?.files.isEmpty != false
				|| provider.fileResolver != nil)
	}

	@concurrent
	func exportedFileURL() async throws -> URL {
		if register.kind == .image {
			guard let url = try await exportedImageFileURLs().first else {
				throw RegisterDragExportError.noExportedImageFile
			}
			return url
		}
		try Task.checkCancellation()
		let snapshot: PasteboardSnapshot?
		if register.localMetadata?.files.isEmpty == false {
			snapshot = await provider.fileResolver?.resolvedCommitSnapshot(
				for: register
			)
		} else {
			snapshot = register.capturedSnapshot
		}
		try Task.checkCancellation()
		guard let snapshot, snapshot.items.count == 1,
			snapshot.items[0].fileURLs.count == 1,
			let url = snapshot.items[0].fileURLs.first
		else {
			throw RegisterDragExportError.fileMissing
		}
		return url
	}

	/// Exposes all deterministic exported image file URLs for this drag's Register.
	@concurrent
	func exportedImageFileURLs() async throws -> [URL] {
		try await provider.exportedImageFileURLs(for: register)
	}
}
