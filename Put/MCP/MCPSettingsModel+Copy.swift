import Foundation

extension MCPSettingsModel {
	/// Copies the loopback endpoint as ordinary text.
	@discardableResult
	func copyEndpoint() -> Bool {
		writeToPasteboard(.plainText(endpoint))
	}

	/// Copies the active token with a transient marker so capture always skips it.
	@discardableResult
	func copyToken() -> Bool {
		guard !token.isEmpty else { return false }
		return writeToPasteboard(Self.secretTextSnapshot(token))
	}

	/// Copies the usable client configuration with a transient marker.
	@discardableResult
	func copyClientConfiguration() -> Bool {
		guard !token.isEmpty else { return false }
		return writeToPasteboard(
			Self.secretTextSnapshot(sampleClientConfiguration)
		)
	}

	private func writeToPasteboard(_ snapshot: PasteboardSnapshot) -> Bool {
		do {
			let changeCount = try pasteboard.write(snapshot)
			recordOwnWrite(changeCount)
			return true
		} catch {
			return false
		}
	}

	private static func secretTextSnapshot(_ text: String) -> PasteboardSnapshot
	{
		PasteboardSnapshot(
			items: [
				PasteboardItemSnapshot(
					representations: [
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.utf8PlainText,
							data: Data(text.utf8)
						),
						PasteboardRepresentationSnapshot(
							type: PasteboardTypeName.transientMarker,
							data: Data("1".utf8)
						),
					]
				)
			]
		)
	}
}
