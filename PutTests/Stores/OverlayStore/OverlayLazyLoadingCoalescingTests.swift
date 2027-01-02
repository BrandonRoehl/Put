import AppKit
import Foundation
import Testing

@testable import Put

struct OverlayLazyLoadingCoalescingTests {
	func summary(_ id: UUID) -> RegisterSummary {
		RegisterSummary(id: id)
	}

	func loadedRegister(id: UUID, text: String) -> LoadedRegister {
		let snapshot = RegisterSnapshot(
			id: id,
			registerBinID: RegisterBinIdentifiers.clipboardHistory,
			kind: .text,
			text: text,
			isSyncEligible: true,
			captureTime: Date(timeIntervalSince1970: 100),
			entryTime: Date(timeIntervalSince1970: 100),
			updatedAt: Date(timeIntervalSince1970: 100)
		)
		return RegisterCardPresentationBuilder.make(
			register: snapshot,
			missingReferences: []
		)
	}

	func waitUntil(_ condition: () -> Bool) async {
		for _ in 0..<10_000 {
			if condition() { return }
			await Task.yield()
		}
		Issue.record("Condition was not met")
	}

	func settleMainActorTasks() async {
		for _ in 0..<8 {
			await Task.yield()
		}
	}

	@Test func repeatedRangeReusesInflightBatchAndSharedIDs() async throws {
		let (a, b) = (UUID(), UUID())
		let gate = RegisterGenerationGate(holding: [1])
		let loader = FakeRegisterLoader(
			active: [summary(a), summary(b)],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				b: loadedRegister(id: b, text: "B"),
			],
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let first = Task { await overlay.setVisibleRange(0..<2) }
		await gate.waitUntilHeld(1)
		let second = Task { await overlay.setVisibleRange(0..<2) }
		await Task.yield()
		await gate.release(1)
		await first.value
		await second.value

		#expect(await loader.batchRequests == [[a, b]])
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "A")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
	}

	@Test func scrollingAndDismissalReleaseDisplayedPayloadsDuringReplacement()
		async
	{
		let ids = (0..<40).map { _ in UUID() }
		let newest = ids[0]
		let last = ids[39]
		let gate = RegisterGenerationGate(holding: [3])
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			searchResults: ["newest": [summary(newest)]],
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "Register \(index)"))
				}
			),
			batchGate: gate
		)
		weak var outgoingIcon: NSImage?
		do {
			let icon = NSImage(size: NSSize(width: 1, height: 1))
			var outgoing = loadedRegister(id: last, text: "Outgoing")
			outgoing.presentation.sourceAppIcon = SendableSourceAppIcon(
				image: icon
			)
			await loader.updateLoaded(outgoing)
			outgoingIcon = icon
		}
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<1)
		#expect(overlay.displayedRegister(for: newest) != nil)
		await overlay.setVisibleRange(39..<40)
		#expect(overlay.displayedRegister(for: newest) == nil)
		#expect(overlay.displayedRegister(for: last) != nil)
		await loader.updateLoaded(loadedRegister(id: last, text: "New"))
		#expect(outgoingIcon != nil)

		overlay.searchQuery = "newest"
		await gate.waitUntilHeld(3)
		#expect(overlay.displayedRegister(for: last) != nil)
		#expect(overlay.displayedRegister(for: ids[38]) == nil)
		overlay.markDismissed()
		#expect(outgoingIcon == nil)
		await gate.waitUntilCancelled(3)
		await gate.release(3)
	}
}
