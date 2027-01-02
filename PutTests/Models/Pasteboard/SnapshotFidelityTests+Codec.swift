import AppKit
import Foundation
import Testing

@testable import Put

extension SnapshotFidelityTests {
	@Test func snapshotCodecPreservesItemsRepresentationsBytesAndOrder() throws
	{
		let snapshot = opaqueSnapshot(includeMarker: true)
		let data = try JSONEncoder().encode(snapshot)
		let decoded = try JSONDecoder().decode(
			PasteboardSnapshot.self,
			from: data
		)
		#expect(decoded == snapshot)
		#expect(decoded.items.map(\.representations.count) == [3, 2])
		#expect(
			decoded.items[0].representations.map(\.type) == [
				PasteboardTypeName.concealedMarker, "com.example.opaque",
				PasteboardTypeName.utf8PlainText,
			]
		)
		#expect(
			decoded.items[0].representations[1].data
				== snapshot.items[0].representations[1].data
		)
		#expect(decoded.containsType(PasteboardTypeName.concealedMarker))
		#expect(decoded.plainTextProjection == "kept\nsecond")
	}
}
