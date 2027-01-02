import AppKit
import Foundation
import Testing

@testable import Put

extension SnapshotFidelityTests {
	@Test func changedPasteboardMidReadDiscardsPartialReadAndRetriesNewest()
		async throws
	{
		let harness = try CaptureHarness()
		let newest = PasteboardSnapshot(items: [
			PasteboardItemSnapshot(representations: [
				PasteboardRepresentationSnapshot(
					type: "com.example.opaque",
					data: Data("newest".utf8)
				),
				PasteboardRepresentationSnapshot(
					type: PasteboardTypeName.utf8PlainText,
					data: Data("newest".utf8)
				),
			])
		])
		harness.pasteboard.provide(.plainText("stale"))
		var raced = false
		harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
			guard !raced else { return }
			raced = true
			pasteboard?.snapshot = newest
			pasteboard?.changeCount += 1
		}

		let outcome = await harness.monitor.pollOnce()
		let registerID = try #require(outcome?.registerID)
		#expect(harness.pasteboard.readCount == 2)
		let register = try #require(try harness.store.register(id: registerID))
		#expect(register.text == "newest")
		#expect(register.capturedSnapshot == newest)
	}

	@Test
	func readFailureAfterChangeRetriesButPersistentFailureSkipsWholeRegister()
		async throws
	{
		let harness = try CaptureHarness()
		harness.pasteboard.provide(opaqueSnapshot())
		harness.pasteboard.readError = .unreadableRepresentation(
			"com.example.opaque"
		)
		#expect(await harness.monitor.pollOnce() == .skipped(.unreadable))
		#expect(try harness.store.registers().isEmpty)

		harness.pasteboard.provide(opaqueSnapshot())
		var failedOnce = false
		harness.pasteboard.onRead = { [weak pasteboard = harness.pasteboard] in
			guard let pasteboard else { return }
			if !failedOnce {
				failedOnce = true
				pasteboard.readError = .unreadableRepresentation(
					"com.example.opaque"
				)
				pasteboard.changeCount += 1
			} else {
				pasteboard.readError = nil
			}
		}
		harness.pasteboard.readError = nil
		let retried = await harness.monitor.pollOnce()
		#expect(try #require(retried).isCaptured)
		#expect(try harness.store.registers().count == 1)
	}

	@Test func coalescingRequiresExactItemsRepresentationsBytesAndOrder()
		async throws
	{
		let harness = try CaptureHarness()
		let base = CaptureTestSupport.baseTime
		let snapshot = opaqueSnapshot()
		harness.pasteboard.provide(snapshot)
		let first = await harness.monitor.pollOnce()
		let firstID = try #require(first?.registerID)

		harness.clock.nowDate = base.addingTimeInterval(5)
		harness.pasteboard.provide(snapshot)
		#expect(await harness.monitor.pollOnce() == .coalesced(firstID))

		var reordered = snapshot
		reordered.items[0].representations.swapAt(0, 1)
		harness.pasteboard.provide(reordered)
		#expect(try #require(await harness.monitor.pollOnce()).isCaptured)

		var changedByte = snapshot
		changedByte.items[1].representations[0].data = Data([9, 9, 9])
		harness.pasteboard.provide(changedByte)
		#expect(try #require(await harness.monitor.pollOnce()).isCaptured)
		#expect(try harness.store.registers().count == 3)
	}
}
