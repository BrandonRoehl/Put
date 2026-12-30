import AppKit
import Foundation
import Testing

@testable import Put

struct ToastPresentationTests {
    private func register(
        kind: RegisterKind = .text,
        snapshot: PasteboardSnapshot?,
        text: String?
    ) throws -> RegisterSnapshot {
        RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: kind,
            text: text,
            snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
            isSyncEligible: kind.supportsSync,
            captureTime: CaptureTestSupport.baseTime,
            entryTime: CaptureTestSupport.baseTime,
            updatedAt: CaptureTestSupport.baseTime
        )
    }

    private func fileItem(_ name: String) -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(representations: [
            PasteboardRepresentationSnapshot(
                type: PasteboardTypeName.fileURL,
                data: Data("file:///tmp/\(name)".utf8)
            )
        ])
    }

    private func imageItem() -> PasteboardItemSnapshot {
        PasteboardItemSnapshot(representations: [
            PasteboardRepresentationSnapshot(
                type: PasteboardTypeName.png,
                data: Data([0x89, 0x50, 0x4e, 0x47])
            )
        ])
    }

    @Test func copyOnlyToastTimingAndKeycapMatchSpec() {
        let toast = ToastSpec.copyOnly
        #expect(toast.message == "Text put on system clipboard")
        #expect(toast.keycap == "⌘V")
        #expect(toast.fadeIn == 0.15)
        #expect(toast.hold == 2.0)
        #expect(toast.fadeOut == 0.3)
        #expect(abs(toast.totalDuration - 2.45) < 0.0001)
        #expect(toast.accessibilityAnnouncement.contains("Text put on system clipboard"))
        #expect(toast.accessibilityAnnouncement.contains("Press Command V to paste."))

        let direct = ToastSpec.directPaste
        #expect(direct.message == "Text put directly")
        #expect(direct.keycap == nil)
        #expect(direct.fadeIn == 0.15)
        #expect(direct.hold == 2.0)
        #expect(direct.fadeOut == 0.3)
        #expect(direct.accessibilityAnnouncement == "Text put directly")
    }

    @Test func toastNounUsesKindLabelsAndFooterCounts() throws {
        let text = try register(snapshot: .plainText("hello"), text: "hello")
        #expect(ToastSpec.copyOnly(for: text).message == "Text put on system clipboard")
        #expect(ToastSpec.directPaste(for: text).message == "Text put directly")
        #expect(ToastSpec.directPaste(for: text).keycap == nil)

        let rich = try register(
            kind: .richText,
            snapshot: PasteboardSnapshot(items: [
                PasteboardItemSnapshot(representations: [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.rtf,
                        data: Data("rtf".utf8)
                    )
                ])
            ]),
            text: "rich"
        )
        #expect(ToastSpec.copyNoun(for: rich) == "Rich text")

        let link = try register(
            kind: .link,
            snapshot: PasteboardSnapshot(items: [
                PasteboardItemSnapshot(representations: [
                    PasteboardRepresentationSnapshot(
                        type: PasteboardTypeName.url,
                        data: Data("https://example.com".utf8)
                    )
                ])
            ]),
            text: "https://example.com"
        )
        #expect(ToastSpec.copyNoun(for: link) == "Link")

        let image = try register(
            kind: .image,
            snapshot: PasteboardSnapshot(items: [imageItem()]),
            text: nil
        )
        #expect(ToastSpec.copyNoun(for: image) == "Image")

        let file = try register(
            kind: .files,
            snapshot: PasteboardSnapshot(items: [fileItem("a.txt")]),
            text: "a.txt"
        )
        #expect(ToastSpec.copyNoun(for: file) == "File")

        let files = try register(
            kind: .files,
            snapshot: PasteboardSnapshot(items: [
                fileItem("a.txt"), fileItem("b.txt"), fileItem("c.txt"),
            ]),
            text: nil
        )
        #expect(ToastSpec.copyOnly(for: files).message == "3 files put on system clipboard")

        let images = try register(
            kind: .image,
            snapshot: PasteboardSnapshot(items: [imageItem(), imageItem()]),
            text: nil
        )
        #expect(ToastSpec.copyNoun(for: images) == "2 images")

        let mixed = try register(
            kind: .text,
            snapshot: CaptureTestSupport.snapshot(text: "first", extraRepresentations: [])
                .appendingItem(
                    imageItem()
                ),
            text: "first"
        )
        #expect(ToastSpec.copyNoun(for: mixed) == "2 items")
        #expect(ToastSpec.directPaste(for: mixed).message == "2 items put directly")
    }

    @Test func toastLayoutIsTopCenterJustBelowMenuBar() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let size = CGSize(width: 240, height: 60)
        let frame = ToastLayout.frame(
            forScreenFrame: screen,
            visibleFrame: visible,
            size: size
        )
        #expect(frame.midX == screen.midX)
        #expect(frame.maxY == visible.maxY - ToastLayout.topMargin)
        #expect(frame.width == size.width)
        #expect(frame.height == size.height)

        let offsetScreen = CGRect(x: -1280, y: 100, width: 1280, height: 1024)
        let offsetVisible = CGRect(x: -1280, y: 100, width: 1280, height: 999)
        let offsetFrame = ToastLayout.frame(
            forScreenFrame: offsetScreen,
            visibleFrame: offsetVisible,
            size: size
        )
        #expect(offsetFrame.midX == offsetScreen.midX)
        #expect(offsetFrame.maxY == offsetVisible.maxY - ToastLayout.topMargin)
    }

    @Test func toastSizeHugsContentAndWrapsAtMaxWidth() {
        let copySize = ToastLayout.size(for: .copyOnly)
        let directSize = ToastLayout.size(for: .directPaste)

        #expect(copySize.width <= ToastLayout.maxWidth)
        #expect(directSize.width <= ToastLayout.maxWidth)
        #expect(directSize.width < copySize.width)
        #expect(directSize.height < copySize.height)
        #expect(directSize.height > 2 * ToastLayout.verticalPadding)

        let long = ToastSpec.notice(
            message: String(repeating: "A long copy notice that must wrap ", count: 8)
        )
        let longSize = ToastLayout.size(for: long)
        #expect(longSize.width == ToastLayout.maxWidth)
        #expect(longSize.height > copySize.height)
        #expect(longSize.height > 2 * ToastLayout.verticalPadding + 20)
    }
}

private extension PasteboardSnapshot {
    func appendingItem(_ item: PasteboardItemSnapshot) -> PasteboardSnapshot {
        PasteboardSnapshot(items: items + [item])
    }
}
