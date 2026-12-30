import Foundation

@testable import Put

extension OverlayStore {
    /// Waits for the scheduled summary request, then explicitly loads the full
    /// visible viewport so behavior tests observe the same production seam.
    func loadVisibleRegistersForTesting() async {
        await waitForPendingSummaryLoad()
        await setVisibleRange(0..<visibleRegisterSummaries.count)
    }

    func presentForTesting(preferClipboardHistory: Bool = false) async {
        markPresented(preferClipboardHistory: preferClipboardHistory)
        await loadVisibleRegistersForTesting()
    }

    func reloadRegistersForTesting() async {
        reloadRegisters()
        await loadVisibleRegistersForTesting()
    }

    func updateSearchForTesting(_ query: String) async {
        searchQuery = query
        await loadVisibleRegistersForTesting()
    }

    func collapseSearchForTesting() async {
        collapseSearch()
        await loadVisibleRegistersForTesting()
    }

    func selectRegisterBinForTesting(id: UUID) async {
        selectRegisterBin(id: id)
        await loadVisibleRegistersForTesting()
    }

    func reloadAfterMutationForTesting() async {
        await loadVisibleRegistersForTesting()
    }
}
