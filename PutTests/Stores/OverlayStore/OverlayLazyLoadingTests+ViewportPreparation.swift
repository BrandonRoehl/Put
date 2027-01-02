import Foundation
import SwiftData
import Testing

@testable import Put

extension OverlayLazyLoadingTests {
	@Test func reloadPreparesTheViewportReachedWhileTheReplacementIsLoading()
		async
	{
		let ids = (0..<6).map { _ in UUID() }
		let gate = RegisterGenerationGate(holding: [3])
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
		let width = OverlayLayout.registerCardWidth
		overlay.updateViewportGeometry(offset: 0, width: width)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		let revision = overlay.displayedRevision
		await loader.replaceActive(Array(ids.prefix(3)).map(summary))
		overlay.reloadRegisters()
		await gate.waitUntilHeld(3)

		let offset =
			4 * (width + OverlayLayout.registerCardSpacing)
			+ OverlayLayout.registerStripHorizontalPadding
		overlay.updateViewportGeometry(offset: offset, width: width)
		await overlay.setVisibleRange(4..<5)
		#expect(overlay.displayedRevision == revision)
		#expect(overlay.visibleRegisterSummaries.map(\.id) == ids)

		await gate.release(3)
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.displayedRevision == revision + 1)
		#expect(
			overlay.visibleRegisterSummaries.map(\.id) == Array(ids.prefix(3))
		)
		#expect(overlay.visibleRegisterIndexRange == 2..<3)
		#expect(overlay.displayedRegister(for: ids[2])?.snapshot.text == "R2")
		#expect(overlay.loadedRegister(for: ids[0]) == nil)
		#expect(
			await loader.batchRequests == [
				[ids[0]], [ids[1]], [ids[0]], [ids[2]], [ids[1]],
			]
		)
	}

	@Test func reloadKeepsTheSelectionMadeWhileTheReplacementIsLoading() async {
		let ids = (0..<3).map { _ in UUID() }
		let gate = RegisterGenerationGate(holding: [3])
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
		overlay.updateViewportGeometry(offset: 0, width: 500)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		overlay.reloadRegisters()
		await gate.waitUntilHeld(3)
		overlay.extendSelectionNext()
		#expect(overlay.selectedRegisterID == ids[1])
		#expect(overlay.selectedRegisterIDs == Set(ids.prefix(2)))

		await gate.release(3)
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.selectedRegisterID == ids[1])
		#expect(overlay.selectedRegisterIDs == Set(ids.prefix(2)))
	}

	@Test func reloadPreparesTheMovedFocusedRegisterWhereTheStripWillRevealIt()
		async
	{
		let ids = (0..<4).map { _ in UUID() }
		let loader = FakeRegisterLoader(
			active: Array(ids.prefix(3)).map(summary),
			loaded: Dictionary(
				uniqueKeysWithValues: ids.enumerated().map { index, id in
					(id, loadedRegister(id: id, text: "R\(index)"))
				}
			)
		)
		let overlay = OverlayStore(loader: loader)
		overlay.updateViewportGeometry(
			offset: 0,
			width: OverlayLayout.registerCardWidth
		)
		overlay.markPresented()
		await overlay.waitForPendingSummaryLoad()

		await loader.replaceActive(
			[ids[3], ids[1], ids[0], ids[2]].map(summary)
		)
		overlay.reloadRegisters()
		await overlay.waitForPendingSummaryLoad()

		#expect(overlay.selectedRegisterID == ids[0])
		#expect(overlay.visibleRegisterIndexRange == 1..<3)
		#expect(overlay.displayedRegister(for: ids[0])?.snapshot.text == "R0")
		#expect(
			await loader.batchRequests == [
				[ids[0]], [ids[1]], [ids[1], ids[0]], [ids[3], ids[2]],
			]
		)
	}
}
