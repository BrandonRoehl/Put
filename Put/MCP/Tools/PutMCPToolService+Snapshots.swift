import Foundation

extension PutMCPToolService {
	static func registerBinSummary(
		_ board: RegisterBinSnapshot,
		registerCount: Int
	) -> MCPJSONValue {
		.object([
			"id": .string(board.id.uuidString),
			"name": .string(board.name),
			"color": .string(board.color.rawValue),
			"is_clipboard_history": .bool(board.isClipboardHistory),
			"register_count": .integer(registerCount),
		])
	}

	static func registerSummary(
		_ register: RegisterSnapshot,
		registerBin: MCPJSONValue
	) -> MCPJSONValue {
		let fullText = plainText(for: register)
		let characterCount = fullText.count
		let preview = String(fullText.prefix(MCPPreviewRules.maxCharacters))
		return .object([
			"id": .string(register.id.uuidString),
			"kind": .string(register.kind.rawValue),
			"text_preview": .string(preview),
			"text_truncated": .bool(
				characterCount > MCPPreviewRules.maxCharacters
			),
			"character_count": .integer(characterCount),
			"source_app": .object([
				"bundle_id": .stringOrNull(register.sourceAppBundleID),
				"name": .stringOrNull(register.sourceAppName),
			]),
			"registerBin": registerBin,
			"capture_time": iso8601(register.captureTime),
			"entry_time": iso8601(register.entryTime),
		])
	}

	static func registerDetail(
		_ register: RegisterSnapshot,
		registerBin: MCPJSONValue
	) -> MCPJSONValue {
		let snapshot = register.capturedSnapshot
		let text = plainText(for: register, snapshot: snapshot)
		let urls = nonFileURLs(for: register, snapshot: snapshot)
		let fileNames = register.fileDisplayNames
		let hasFileData =
			register.kind == .files
			|| !(register.localMetadata?.files.isEmpty ?? true)
			|| snapshot?.items.contains(where: { item in
				item.hasFileData || !item.fileURLs.isEmpty
			}) == true
		let hasImageData =
			register.kind == .image
			|| snapshot?.items.contains(where: { item in
				item.hasImageData || item.kind == .image
			}) == true
		let hasAttachments =
			snapshot?.items.contains(where: \.containsInlineAttachments) == true
		let isLocalOnly =
			hasImageData || hasFileData || hasAttachments
			|| register.localPayload != nil
			|| snapshot?.containsLocalOnlyContent == true
		return .object([
			"id": .string(register.id.uuidString),
			"kind": .string(register.kind.rawValue),
			"text": .string(text),
			"urls": .array(urls.map { .string($0) }),
			"file_names": .array(fileNames.map { .string($0) }),
			"source_app": .object([
				"bundle_id": .stringOrNull(register.sourceAppBundleID),
				"name": .stringOrNull(register.sourceAppName),
			]),
			"registerBin": registerBin,
			"capture_time": iso8601(register.captureTime),
			"entry_time": iso8601(register.entryTime),
			"is_local_only": .bool(isLocalOnly),
			"has_image_data": .bool(hasImageData),
			"has_file_data": .bool(hasFileData),
		])
	}

	static func plainText(for register: RegisterSnapshot) -> String {
		plainText(for: register, snapshot: register.capturedSnapshot)
	}

	private static func plainText(
		for register: RegisterSnapshot,
		snapshot: PasteboardSnapshot?
	) -> String {
		if let text = register.text, !text.isEmpty { return text }
		if let snapshot, let projection = snapshot.plainTextProjection {
			return projection
		}
		if let metadata = register.localMetadata, !metadata.files.isEmpty {
			return metadata.fileDisplayNames.joined(separator: "\n")
		}
		return register.text ?? ""
	}

	private static func nonFileURLs(
		for register: RegisterSnapshot,
		snapshot: PasteboardSnapshot?
	) -> [String] {
		var urls: [String] = []
		var seen = Set<String>()
		func append(_ raw: String?) {
			guard let raw else { return }
			let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
			guard !trimmed.isEmpty, seen.insert(trimmed).inserted else {
				return
			}
			urls.append(trimmed)
		}
		if let snapshot {
			for item in snapshot.items {
				for representation in item.representations
				where PasteboardTypeName.nonFileURLTypes.contains(
					representation.type
				) {
					if let url = PasteboardItemSnapshot.parseURL(
						representation.data
					),
						!url.isFileURL
					{
						append(url.absoluteString)
					}
				}
				if let fallback = item.plainTextFallback,
					RegisterKindClassifier.isSingleAbsoluteURL(fallback)
				{
					append(fallback)
				}
			}
		}
		if urls.isEmpty, register.kind == .link, let text = register.text,
			RegisterKindClassifier.isSingleAbsoluteURL(text)
		{
			append(text)
		}
		return urls
	}

	private static func iso8601(_ date: Date?) -> MCPJSONValue {
		guard let date else { return .null }
		let formatter = ISO8601DateFormatter()
		formatter.formatOptions = [
			.withInternetDateTime, .withFractionalSeconds,
		]
		return .string(formatter.string(from: date))
	}
}
