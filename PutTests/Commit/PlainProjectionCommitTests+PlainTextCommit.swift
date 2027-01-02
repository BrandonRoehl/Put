import AppKit
import Foundation
import Testing

@testable import Put

extension PlainProjectionCommitTests {
	@Test func imageOnlyProjectionIsNilAndPlainCommitFallsBackToFullSnapshot()
		async throws
	{
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.png, Data([0x89, 0x50]))
			])
		])
		#expect(snapshot.plainTextProjection == nil)
		let register = try register(
			kind: .image,
			snapshot: snapshot,
			text: "unrelated stale text"
		)
		let full = try #require(await CommitPlanner.plan(for: register))
		#expect(full.pasteboardSnapshot == snapshot)
		#expect(!full.isPlainTextOnly)

		let plainMode = try #require(
			await CommitPlanner.plan(for: register, plainTextOnly: true)
		)
		#expect(plainMode.pasteboardSnapshot == snapshot)
		#expect(!plainMode.isPlainTextOnly)
	}

	@Test
	func
		fullCommitWritesAllRichRepresentationsAndPlainCommitWritesProjectionOnly()
		async throws
	{
		let attributed = NSAttributedString(string: "Hello rich")
		let rtf = try #require(RichTextCodec.encode(attributed, type: .rtf))
		let html = try #require(RichTextCodec.encode(attributed, type: .html))
		let snapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.html, html),
				rep(PasteboardTypeName.rtf, rtf),
				rep(PasteboardTypeName.utf8PlainText, "Hello rich"),
				rep("com.example.opaque", Data([1, 2, 3])),
			])
		])
		let register = try register(
			kind: .richText,
			snapshot: snapshot,
			text: "Hello rich"
		)

		let full = try #require(await CommitPlanner.plan(for: register))
		#expect(full.pasteboardSnapshot == snapshot)
		#expect(!full.isPlainTextOnly)
		#expect(full.pasteboardSnapshot.items.first?.representations.count == 4)

		let plain = try #require(
			await CommitPlanner.plan(for: register, plainTextOnly: true)
		)
		#expect(plain.isPlainTextOnly)
		#expect(plain.pasteboardSnapshot == .plainText("Hello rich"))
		#expect(plain.pasteboardSnapshot.items.count == 1)
		#expect(
			plain.pasteboardSnapshot.items.first?.representations.count == 1
		)
	}

	@Test func fileAndMultiItemPlainCommitsUseProjectedStringsOnly()
		async throws
	{
		let fileSnapshot = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.fileURL, "file:///Users/me/report.pdf"),
				rep(PasteboardTypeName.utf8PlainText, "report.pdf"),
			])
		])
		let fileRegister = try register(
			kind: .files,
			snapshot: fileSnapshot,
			text: "/Users/me/report.pdf"
		)
		let filePlan = try #require(
			await CommitPlanner.plan(for: fileRegister, plainTextOnly: true)
		)
		#expect(
			filePlan.pasteboardSnapshot == .plainText("/Users/me/report.pdf")
		)

		let multi = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.utf8PlainText, "one")
			]),
			PasteboardItemSnapshot(representations: [
				rep(PasteboardTypeName.utf8PlainText, "two")
			]),
		])
		let multiRegister = try register(
			kind: .text,
			snapshot: multi,
			text: "one\ntwo"
		)
		let multiPlan = try #require(
			await CommitPlanner.plan(for: multiRegister, plainTextOnly: true)
		)
		#expect(multiPlan.pasteboardSnapshot == .plainText("one\ntwo"))
	}

	@Test func plainTextModifierAndOverlayControllerUseHeldShiftAtCommitTime()
		async throws
	{
		let modifier = PlainTextModifier.shift
		#expect(modifier.isHeld(in: .shift))
		#expect(modifier.isHeld(in: [.shift, .command]))
		#expect(!modifier.isHeld(in: []))
		#expect(!modifier.isHeld(in: .option))

		let snapshot = CaptureTestSupport.snapshot(
			text: "Hello",
			extraRepresentations: [
				rep(PasteboardTypeName.rtf, Data("rtf".utf8))
			]
		)
		let register = try register(
			kind: .richText,
			snapshot: snapshot,
			text: "Hello"
		)
		let pasteboard = FakePasteboard()
		let presenter = FakeToastPresenter()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: presenter,
			recordOwnWrite: { _ in }
		)
		let store = OverlayStore(loader: LocalRegisterLoader())
		var flags: NSEvent.ModifierFlags = []
		let controller = OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: executor,
			modifierFlagsProvider: { flags }
		)

		store.updateModifierFlags(.shift)
		#expect(store.isPlainTextModifierHeld)

		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == snapshot)

		flags = .shift
		await controller.commit(register)?.value
		#expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))
		store.markDismissed()
		#expect(!store.isPlainTextModifierHeld)
	}
}
