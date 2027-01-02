import AppKit
import Foundation

@testable import Put

extension CardMetadataTests {
	func rep(_ type: String, _ string: String)
		-> PasteboardRepresentationSnapshot
	{
		PasteboardRepresentationSnapshot(type: type, data: Data(string.utf8))
	}

	func register(
		kind: RegisterKind,
		items: [PasteboardItemSnapshot],
		text: String?,
		app: String? = "Safari"
	) throws -> RegisterSnapshot {
		let snapshot = PasteboardSnapshot(items: items)
		return RegisterSnapshot(
			id: UUID(),
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: kind,
			text: text,
			sourceAppName: app,
			snapshotPayload: try JSONEncoder().encode(snapshot),
			isSyncEligible: kind.supportsSync,
			captureTime: CaptureTestSupport.baseTime,
			entryTime: CaptureTestSupport.baseTime,
			updatedAt: CaptureTestSupport.baseTime
		)
	}
}
