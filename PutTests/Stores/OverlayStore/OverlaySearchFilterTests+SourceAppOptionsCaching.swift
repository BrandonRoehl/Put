import Foundation
import Testing

@testable import Put

extension OverlaySearchFilterTests {
	@Test
	func sourceAppOptionsLoadOncePerScopeNotPerKeystrokeAndRejectStaleWork()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .blue,
			at: base
		)
		_ = try saveFiltered(
			"Alpha History",
			boardID: historyID,
			sourceAppName: "Notes",
			captureTime: base,
			in: store
		)
		_ = try saveFiltered(
			"Alpha A",
			boardID: boardA.id,
			bundleID: "com.apple.Safari",
			sourceAppName: "Safari",
			captureTime: base,
			in: store
		)
		let fetches = RegisterFetchRecorder()
		let loader = SwiftDataRegisterLoader(
			container: store.container,
			fetchObserver: { fetches.record($0) }
		)
		let overlay = makeOverlay(store: store, loader: loader)
		await overlay.presentForTesting()
		overlay.toggleSearch()
		await overlay.loadVisibleRegistersForTesting()
		let sourceFetchCountAfterExpand = fetches.observations.filter {
			$0.purpose == .sourceApps
		}.count
		#expect(sourceFetchCountAfterExpand == 1)
		#expect(overlay.searchSourceAppOptions.map(\.displayName) == ["Notes"])

		// Keystrokes query storage but do not refetch Source app choices.
		await overlay.updateSearchForTesting("a")
		await overlay.updateSearchForTesting("al")
		await overlay.updateSearchForTesting("alp")
		#expect(
			fetches.observations.filter { $0.purpose == .sourceApps }.count
				== sourceFetchCountAfterExpand
		)

		// Scope changes load choices once for the new scope.
		overlay.toggleSearchRegisterBin(id: boardA.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(
			fetches.observations.filter { $0.purpose == .sourceApps }.count
				== sourceFetchCountAfterExpand + 1
		)
		#expect(
			overlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)

		// Rapid scope changes cancel obsolete options loads and keep the latest scope.
		let gate = RegisterGenerationGate(holding: [1, 2])
		let snapshots = try store.registers()
		let local = LocalRegisterLoader(
			registers: snapshots,
			onRequest: { request in
				if case .sourceApps(let index, _) = request {
					await gate.hold(index)
				}
			}
		)
		let gatedOverlay = OverlayStore(loader: local)
		gatedOverlay.markPresented()
		gatedOverlay.setRegisterBins([
			.clipboardHistory(),
			RegisterBinSnapshot(id: boardA.id, name: "A"),
		])
		await gatedOverlay.waitForPendingSummaryLoad()
		gatedOverlay.toggleSearch()
		await gate.waitUntilHeld(1)
		gatedOverlay.toggleSearchRegisterBin(id: boardA.id)
		await gate.waitUntilHeld(2)
		await gate.waitUntilCancelled(1)
		await gate.release(2)
		await gate.release(1)
		await gatedOverlay.waitForPendingSummaryLoad()
		#expect(
			gatedOverlay.searchSourceAppOptions.map(\.displayName) == [
				"Notes", "Safari",
			]
		)
		#expect(
			gatedOverlay.searchFilters.registerBinIDs == [historyID, boardA.id]
		)
	}
}
