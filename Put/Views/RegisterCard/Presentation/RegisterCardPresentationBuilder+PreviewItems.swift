import Foundation

nonisolated extension RegisterCardPresentationBuilder {
	static func decodedPreviewItems(
		metadata: RegisterCardMetadata,
		singleRichText: AttributedString?
	) -> [RegisterPreviewContentItem] {
		metadata.items.map { item in
			switch item {
			case .text(let text):
				return .text(text)
			case .richText(let data, let plainText):
				let attributed =
					singleRichText
					?? RegisterCardAttributedText.make(
						data: data,
						plainText: plainText
					)
				return .richText(attributed, plainText: plainText)
			case .link(let text):
				return .link(text)
			case .image(let data):
				return .image(data)
			case .file(
				let name,
				let isZip,
				let isMissing,
				let missingReferenceIndex
			):
				return .file(
					name: name,
					isZip: isZip,
					isMissing: isMissing,
					missingReferenceIndex: missingReferenceIndex
				)
			}
		}
	}

	static func decodedRichText(
		register: RegisterSnapshot,
		metadata: RegisterCardMetadata
	) -> AttributedString? {
		guard metadata.template == .richText else { return nil }
		guard case .richText(let data, let plainText) = metadata.items.first
		else {
			return AttributedString(
				plainPreviewText(register: register, metadata: metadata)
			)
		}
		return RegisterCardAttributedText.make(data: data, plainText: plainText)
	}

	static func plainPreviewText(
		register: RegisterSnapshot,
		metadata: RegisterCardMetadata
	) -> String {
		guard let first = metadata.items.first else {
			return register.text ?? ""
		}
		switch first {
		case .text(let text): return text
		case .richText(_, let plainText): return plainText
		case .link(let text): return text
		case .image, .file: return register.text ?? ""
		}
	}

	static func decodedImage(metadata: RegisterCardMetadata)
		-> DecodedRegisterImage?
	{
		guard metadata.template == .image else { return nil }
		guard case .image(let data) = metadata.items.first else { return nil }
		return decodeImage(data)
	}

	static func decodedMixedItems(
		metadata: RegisterCardMetadata
	) -> [RegisterCardDecodedPreviewItem] {
		guard metadata.template == .mixed else { return [] }
		return mixedSourceItems(metadata: metadata).map { item in
			switch item {
			case .text(let text):
				return .text(text)
			case .richText(let data, let plainText):
				return .richText(
					RegisterCardAttributedText.make(
						data: data,
						plainText: plainText
					),
					plainText: plainText
				)
			case .link(let text):
				return .link(text)
			case .image(let data):
				return .image(decodeImage(data))
			case .file(
				let name,
				let isZip,
				let isMissing,
				let missingReferenceIndex
			):
				return .file(
					name: name,
					isZip: isZip,
					isMissing: isMissing,
					missingReferenceIndex: missingReferenceIndex
				)
			}
		}
	}

	static func mixedSourceItems(
		metadata: RegisterCardMetadata
	) -> [RegisterCardPreviewItem] {
		guard metadata.hasMissingReference else {
			return Array(metadata.items.prefix(2))
		}
		let missing = metadata.items.filter { item in
			if case .file(_, _, true, _) = item { return true }
			return false
		}
		guard !missing.isEmpty else { return Array(metadata.items.prefix(2)) }
		return Array(
			(missing + metadata.items.filter { !missing.contains($0) }).prefix(
				2
			)
		)
	}
}
