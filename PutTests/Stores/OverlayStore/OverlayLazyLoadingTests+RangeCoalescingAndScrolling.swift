import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func rapidViewportRangesCoalesceOverlappingInflightIDs() async throws
	{
		let ids = (0..<5).map { _ in UUID() }
		let (a, b, c) = (ids[0], ids[1], ids[2])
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

		let first = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilHeld(1)
		let second = Task { await overlay.setVisibleRange(1..<2) }
		await gate.waitUntilHeld(2)
		let requests = await loader.batchRequests
		await gate.release(1)
		await gate.release(2)
		await first.value
		await second.value

		#expect(requests == [[a, b], [c]])
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
		#expect(overlay.loadedRegister(for: c)?.snapshot.text == "R2")
		#expect(await loader.batchRequests == requests)
	}

	@Test
	func returningToAnInflightRangeCancelsObsoleteWorkWithoutDuplicateReads()
		async throws
	{
		let ids = (0..<4).map { _ in UUID() }
		let (a, b, c, d) = (ids[0], ids[1], ids[2], ids[3])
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

		let firstA = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilHeld(1)
		let rangeB = Task { await overlay.setVisibleRange(3..<4) }
		await gate.waitUntilHeld(2)
		let latestA = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilCancelled(2)
		await gate.release(1)
		await gate.release(2)
		await firstA.value
		await rangeB.value
		await latestA.value

		#expect(await loader.batchRequests == [[a, b], [c, d]])
		#expect(await loader.batchCancellationStates[1] == true)
		#expect(await loader.batchCancellationStates[2] == true)
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
		#expect(overlay.loadedRegister(for: c) == nil)
		#expect(overlay.loadedRegister(for: d) == nil)
	}

	@Test func cancelledSharedReadRetriesAfterItFinishes() async throws {
		let ids = (0..<4).map { _ in UUID() }
		let (a, b, c, d) = (ids[0], ids[1], ids[2], ids[3])
		let gate = RegisterGenerationGate(holding: [1, 2])
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			),
			batchGate: gate,
			throwsOnCancellation: true
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let firstA = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilHeld(1)
		let rangeB = Task { await overlay.setVisibleRange(3..<4) }
		await gate.waitUntilHeld(2)
		let latestA = Task { await overlay.setVisibleRange(0..<1) }
		await gate.waitUntilCancelled(2)
		await gate.release(1)
		await gate.release(2)
		await firstA.value
		await rangeB.value
		await latestA.value

		let thirdStart = try #require(await loader.batchStartEvents[3])
		let firstFinish = try #require(await loader.batchFinishEvents[1])
		#expect(await loader.batchRequests == [[a, b], [c, d], [a, b]])
		#expect(thirdStart > firstFinish)
		#expect(overlay.loadedRegister(for: a)?.snapshot.text == "R0")
		#expect(overlay.loadedRegister(for: b)?.snapshot.text == "R1")
		#expect(overlay.loadedRegister(for: c) == nil)
		#expect(overlay.loadedRegister(for: d) == nil)
	}

	@Test func scrollingOneCardReusesOverscanAndEvictsDistantRegisters()
		async throws
	{
		let ids = (0..<6).map { _ in UUID() }
		let loader = FakeRegisterLoader(
			active: ids.map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			)
		)
		let overlay = OverlayStore(loader: loader)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		await overlay.setVisibleRange(0..<2)
		#expect(await loader.batchRequests == [[ids[0], ids[1], ids[2]]])
		#expect(await loader.presentationBuilds == 3)

		await overlay.setVisibleRange(1..<3)
		#expect(overlay.preparedRegisterIndexRange == 0..<4)
		#expect(await loader.batchRequests.last == [ids[3]])
		#expect(await loader.batchRequests.count == 2)
		#expect(await loader.presentationBuilds == 4)
		for id in ids[0...3] {
			#expect(overlay.loadedRegister(for: id) != nil)
		}

		await overlay.setVisibleRange(2..<4)
		#expect(overlay.preparedRegisterIndexRange == 1..<5)
		#expect(overlay.loadedRegister(for: ids[0]) == nil)
		#expect(await loader.batchRequests.last == [ids[4]])
		#expect(await loader.presentationBuilds == 5)
		for id in ids[1...4] {
			#expect(overlay.loadedRegister(for: id) != nil)
		}

		await overlay.setVisibleRange(3..<5)
		#expect(overlay.preparedRegisterIndexRange == 2..<6)
		#expect(overlay.loadedRegister(for: ids[1]) == nil)
		#expect(await loader.batchRequests.last == [ids[5]])
		#expect(await loader.presentationBuilds == 6)
		#expect(
			await loader.batchRequests == [
				[ids[0], ids[1], ids[2]],
				[ids[3]],
				[ids[4]],
				[ids[5]],
			]
		)
	}
}
