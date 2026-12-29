import AppKit
import Carbon
import CoreGraphics
import SwiftUI
import Testing

@testable import Put

struct PasteboardSnapshotTests {
    @Test func plainTextProjectionUsesItemOrderAndPlainTextPriority() {
        let snapshot = PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("first".utf8)
                        ),
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.text,
                            data: Data("ignored".utf8)
                        ),
                    ]
                ),
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: "public.png",
                            data: Data([1, 2, 3])
                        )
                    ]
                ),
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(
                            type: PasteboardTypeName.utf8PlainText,
                            data: Data("third".utf8)
                        )
                    ]
                ),
            ]
        )
        #expect(snapshot.plainTextProjection == "first\nthird")
        #expect(snapshot.representationByteCount == 5 + 7 + 3 + 5)
        #expect(PasteboardSnapshot.plainText("solo").plainTextProjection == "solo")
        #expect(PasteboardSnapshot(items: []).isEmpty)
        #expect(PasteboardSnapshot(items: []).plainTextProjection == nil)
    }

    @Test func snapshotEncodesDecodesAndPreservesMarkers() throws {
        let snapshot = CaptureTestSupport.markerSnapshot(
            text: "data",
            marker: PasteboardTypeName.concealedMarker
        )
        let data = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(PasteboardSnapshot.self, from: data)
        #expect(decoded == snapshot)
        #expect(decoded.containsType(PasteboardTypeName.concealedMarker))
        #expect(!decoded.containsType(PasteboardTypeName.transientMarker))
    }
}
