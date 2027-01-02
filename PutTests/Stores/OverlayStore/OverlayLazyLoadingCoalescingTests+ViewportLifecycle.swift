import AppKit
import Foundation
import Testing

@testable import Put

extension OverlayLazyLoadingCoalescingTests {
	@Test func adjacentOverscanRangeReusesInflightIDsWithoutDuplicates()
		async throws
	{
		let ids = (0..<6).map { _ in UUID() }
		let gate = RegisterGenerationGate()
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			),
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let first = Task { await overlay.setVisibleRange(0..<2) }
		await gate.waitUntilHeld(1)
		let second = Task { await overlay.setVisibleRange(1..<3) }
		await gate.waitUntilHeld(2)
		#expect(
			await loader.batchRequests == [[ids[0], ids[1], ids[2]], [ids[3]]]
		)

		await gate.release(1)
		await gate.release(2)
		await first.value
		await second.value

		#expect(
			await loader.batchRequests == [[ids[0], ids[1], ids[2]], [ids[3]]]
		)
		#expect(await loader.batchCancellationStates[1] == false)
		#expect(await loader.batchCancellationStates[2] == false)
		#expect(await loader.presentationBuilds == 4)
		for id in ids[0...3] {
			#expect(overlay.loadedRegister(for: id) != nil)
		}
		#expect(overlay.loadedRegister(for: ids[4]) == nil)
	}

	@Test func staleViewportCompletionCannotEvictOrOverwriteCurrentRange()
		async throws
	{
		let ids = (0..<5).map { _ in UUID() }
		let (a, b) = (ids[0], ids[1])
		let (d, e) = (ids[3], ids[4])
		let gate = RegisterGenerationGate()
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			),
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let rangeAB = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilHeld(1)
		let rangeDE = Task { await overlay.setVisibleRange(4..<5) }
		await gate.waitUntilHeld(2)
		await gate.waitUntilCancelled(1)

		await gate.release(2)
		await rangeDE.value
		#expect(overlay.loadedRegister(for: d)?.snapshot.text == "R3")
		#expect(overlay.loadedRegister(for: e)?.snapshot.text == "R4")

		await gate.release(1)
		await rangeAB.value

		#expect(overlay.loadedRegister(for: a) == nil)
		#expect(overlay.loadedRegister(for: b) == nil)
		#expect(overlay.loadedRegister(for: d)?.snapshot.text == "R3")
		#expect(overlay.loadedRegister(for: e)?.snapshot.text == "R4")
		#expect(await loader.batchRequests == [[a, b], [d, e]])
		#expect(await loader.batchCancellationStates[1] == true)
	}

	@Test func registerBinSwitchCancelsOldViewportAndIgnoresStaleCompletion()
		async throws
	{
		let (a, c) = (UUID(), UUID())
		let otherBoardID = UUID()
		let gate = RegisterGenerationGate(holding: [1])
		let loader = FakeRegisterLoader(
			active: [summary(a)],
			summariesByRegisterBin: [otherBoardID: [summary(c)]],
			loaded: [
				a: loadedRegister(id: a, text: "A"),
				c: loadedRegister(id: c, text: "C"),
			],
			batchGate: gate
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		overlay.setRegisterBins([
			.clipboardHistory(),
			RegisterBinSnapshot(id: otherBoardID, name: "Other"),
		])

		let oldRange = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilHeld(1)
		overlay.selectRegisterBin(id: otherBoardID)
		await gate.waitUntilCancelled(1)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [c])

		await overlay.setVisibleRange(0..<1)
		#expect(overlay.loadedRegister(for: c)?.snapshot.text == "C")

		await gate.release(1)
		await oldRange.value

		#expect(overlay.activeRegisterSummaries.map(\.id) == [c])
		#expect(overlay.visibleRegisterSummaries.map(\.id) == [c])
		#expect(overlay.loadedRegister(for: c)?.snapshot.text == "C")
		#expect(overlay.loadedRegister(for: a) == nil)
		#expect(await loader.batchRequests == [[a], [c]])
		#expect(await loader.batchCancellationStates[1] == true)
	}

	@Test func dismissalCancelsInflightViewportAndReopenLoadsFreshData()
		async throws
	{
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

		let rangeTask = Task { await overlay.setVisibleRange(0..<2) }
		await gate.waitUntilHeld(1)
		overlay.markDismissed()
		await gate.waitUntilCancelled(1)
		await gate.release(1)
		await rangeTask.value

		#expect(await loader.batchCancellationStates[1] == true)
		#expect(overlay.loadedRegister(for: a) == nil)
		#expect(overlay.loadedRegister(for: b) == nil)

		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()
		await overlay.setVisibleRange(0..<2)

		#expect(await loader.batchRequests == [[a, b], [a, b]])
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "A")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "B")
	}
}
