import AppKit
import Foundation
import Testing

@testable import Put

struct SnapshotFidelityTests {
	func opaqueSnapshot(
		_ byteCount: Int = 32,
		includeMarker: Bool = false
	) -> PasteboardSnapshot {
		let custom = Data((0..<byteCount).map { UInt8($0 % 251) })
		var reps: [PasteboardRepresentationSnapshot] = []
		if includeMarker {
			reps.append(
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.concealedMarker,
					data: Data("1".utf8)
				)
			)
		}
		reps.append(
			PasteboardRepresentationSnapshot(
				type: "com.example.opaque",
				data: custom
			)
		)
		reps.append(
			PasteboardRepresentationSnapshot(
				type: PasteboardTypeName.utf8PlainText,
				data: Data("kept".utf8)
			)
		)
		return PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: reps),
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.custom",
					data: Data([1, 2, 3])
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("second".utf8)
				),
			]),
		])
	}
}
