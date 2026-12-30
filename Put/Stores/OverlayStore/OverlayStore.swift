import AppKit
import Foundation
import Observation

/// Presentation, Putboard, and selection state for the Putboard overlay.
///
/// The app composition injects a background `RegisterLoading` so the overlay
/// lists lightweight summaries and loads full Register payloads only for the
/// visible viewport. Without a loader (previews and existing unit tests) the
/// overlay eagerly loads all Registers synchronously through `store`.
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var putboards: [PutboardSnapshot] = [.clipboardHistory()]
    private(set) var activePutboardID: UUID = PutboardIdentifiers.clipboardHistory
    private(set) var activeRegisterSummaries: [RegisterSummary] = []
    private(set) var visibleRegisterSummaries: [RegisterSummary] = []
    private(set) var isLoadingSummaries = false
    private var loadedRegisters: [UUID: LoadedRegister] = [:] {
        didSet {
            guard let previewed = previewRegisterID,
                loadedRegisters[previewed] == nil
            else { return }
            dismissPreview()
        }
    }
    private(set) var selectedRegisterID: UUID?
    private(set) var previewRegisterID: UUID?
    var plainTextModifier: PlainTextModifier = .shift
    var quickPasteModifier: PlainTextModifier = .command
    var alwaysPastePlainText = false
    private(set) var isPlainTextModifierHeld = false
    private(set) var isQuickPasteModifierHeld = false
    private(set) var isSearchExpanded = false
    private(set) var isSearchFieldFocused = false
    private(set) var editingPutboardID: UUID?
    private(set) var searchResetToken = 0
    private(set) var scrollToStartToken = 0
    private(set) var scrollToSelectionToken = 0
    private var searchQueryStorage = ""

    @ObservationIgnored
    let store: (any PutStore)?

    @ObservationIgnored
    let fileReferences: (any FileReferenceServicing)?

    @ObservationIgnored
    let loader: (any RegisterLoading)?

    @ObservationIgnored
    private var previewPopoverWindowNumber: Int?

    @ObservationIgnored
    private var summaryLoadGeneration = 0

    @ObservationIgnored
    private var viewportLoadGeneration = 0

    @ObservationIgnored
    private var registerDataGeneration = 0

    @ObservationIgnored
    private var nextViewportRequestID = 0

    private enum ViewportLoadOutcome {
        case loaded([LoadedRegister])
        case cancelled
        case failed
    }

    private struct ViewportLoadRequest {
        let id: Int
        let dataGeneration: Int
        let ids: [UUID]
        let task: Task<ViewportLoadOutcome, Never>
    }

    @ObservationIgnored
    private var viewportRequests: [Int: ViewportLoadRequest] = [:]

    @ObservationIgnored
    private var inFlightViewportRequests: [UUID: Int] = [:]

    @ObservationIgnored
    var registerActionGeneration = 0

    @ObservationIgnored
    var pendingRegisterActionTask: Task<RegisterSnapshot?, Never>?

    @ObservationIgnored
    private var visibleIndexRange: Range<Int> = 0..<0

    @ObservationIgnored
    private var pendingSummaryTask: Task<Void, Never>?

    @ObservationIgnored
    var onCommit: ((RegisterSnapshot) -> Void)?

    @ObservationIgnored
    var onStoreMutated: (() -> Void)?

    @ObservationIgnored
    var onNotice: ((ToastSpec) -> Void)?

    init(
        store: (any PutStore)? = nil,
        fileReferences: (any FileReferenceServicing)? = nil,
        loader: (any RegisterLoading)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil
    ) {
        self.store = store
        self.fileReferences = fileReferences
        self.loader = loader
        self.onCommit = onCommit
    }

    var usesLazyLoading: Bool {
        loader != nil
    }

    var activePutboard: PutboardSnapshot {
        putboards.first { $0.id == activePutboardID } ?? .clipboardHistory()
    }

    var searchQuery: String {
        get { searchQueryStorage }
        set { updateSearchQuery(newValue) }
    }

    /// Registers in the active Putboard (eager mode: all; lazy mode: loaded viewport).
    var registers: [RegisterSnapshot] {
        activeRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
    }

    /// Registers in the active Putboard matching the current query, in order.
    var visibleRegisters: [RegisterSnapshot] {
        visibleRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
    }

    var filteredRegisters: [RegisterSnapshot] {
        visibleRegisters
    }

    var isEditingPutboardName: Bool {
        editingPutboardID != nil
    }

    var isPreviewPresented: Bool {
        previewRegisterID != nil
    }

    func isPreviewPresented(for registerID: UUID) -> Bool {
        previewRegisterID == registerID && selectedRegisterID == registerID
    }

    func togglePreview() {
        guard let selectedRegisterID, loadedRegisters[selectedRegisterID] != nil else {
            dismissPreview()
            return
        }
        if previewRegisterID == selectedRegisterID {
            dismissPreview()
        } else {
            previewRegisterID = selectedRegisterID
        }
    }

    func dismissPreview() {
        previewRegisterID = nil
        previewPopoverWindowNumber = nil
    }

    func setPreviewPopoverWindowNumber(_ windowNumber: Int?) {
        guard let windowNumber else { return }
        previewPopoverWindowNumber = windowNumber
    }

    func isPreviewPopoverWindowNumber(_ windowNumber: Int) -> Bool {
        previewPopoverWindowNumber == windowNumber
    }

    func isPreviewPopoverWindow(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return isPreviewPopoverWindowNumber(window.windowNumber)
    }

    var activePlainTextGlyph: String? {
        isPlainTextModifierHeld ? plainTextModifier.displayGlyph : nil
    }

    var emptyState: PutboardEmptyState? {
        if usesLazyLoading && isLoadingSummaries && activeRegisterSummaries.isEmpty {
            return nil
        }
        if !searchQueryStorage.isEmpty && visibleRegisterSummaries.isEmpty {
            return .noSearchResults
        }
        guard activeRegisterSummaries.isEmpty else { return nil }
        return activePutboard.isClipboardHistory ? .clipboardHistory : .customPutboard
    }

    func markPresented(preferClipboardHistory: Bool = false) {
        isPresented = true
        loadPutboards()
        if preferClipboardHistory {
            activePutboardID = PutboardIdentifiers.clipboardHistory
            persistLastViewedPutboard(activePutboardID)
        } else {
            restoreLastViewedPutboard()
        }
        isSearchFieldFocused = false
        resetBoardPresentationAndLoadRegisters()
    }

    func markDismissed() {
        registerActionGeneration += 1
        pendingRegisterActionTask?.cancel()
        pendingRegisterActionTask = nil
        isPresented = false
        dismissPreview()
        setSelectedRegisterID(nil)
        isPlainTextModifierHeld = false
        isQuickPasteModifierHeld = false
        isSearchExpanded = false
        isSearchFieldFocused = false
        searchQueryStorage = ""
        editingPutboardID = nil
        searchResetToken += 1
        scrollToStartToken += 1
        if usesLazyLoading {
            pendingSummaryTask?.cancel()
            pendingSummaryTask = nil
            summaryLoadGeneration += 1
            registerDataGeneration += 1
            viewportLoadGeneration += 1
            cancelAllViewportRequests()
            isLoadingSummaries = false
            loadedRegisters = [:]
            visibleIndexRange = 0..<0
        }
    }

    func updateModifierFlags(_ flags: NSEvent.ModifierFlags) {
        let plainTextHeld = plainTextModifier.isHeld(in: flags)
        let quickPasteHeld = quickPasteModifier.isHeld(in: flags)
        if plainTextHeld != isPlainTextModifierHeld {
            isPlainTextModifierHeld = plainTextHeld
        }
        if quickPasteHeld != isQuickPasteModifierHeld {
            isQuickPasteModifierHeld = quickPasteHeld
        }
    }

    func toggleSearch() {
        if isSearchExpanded {
            collapseSearch()
        } else {
            expandSearch()
        }
    }

    func expandSearch() {
        dismissPreview()
        isSearchExpanded = true
        isSearchFieldFocused = true
    }

    func collapseSearch() {
        dismissPreview()
        isSearchExpanded = false
        isSearchFieldFocused = false
        let queryChanged = !searchQueryStorage.isEmpty
        searchQueryStorage = ""
        searchResetToken += 1
        scrollToSelectionToken += 1
        if usesLazyLoading {
            if queryChanged {
                scheduleLazySummaryLoad(
                    query: "",
                    completion: .keepSelectionAndRevealSelection
                )
            }
        } else {
            visibleRegisterSummaries = activeRegisterSummaries
        }
    }

    func updateSearchQuery(_ newValue: String) {
        guard newValue != searchQueryStorage else { return }
        dismissPreview()
        searchQueryStorage = newValue
        if usesLazyLoading {
            scheduleLazySummaryLoad(query: newValue, completion: .keepSelection)
        } else {
            visibleRegisterSummaries = filterSummariesForQuery(activeRegisterSummaries)
        }
    }

    func setSearchFieldFocused(_ focused: Bool) {
        isSearchFieldFocused = focused
    }

    /// Quick Paste badge for a 1-based visible slot, only while its modifier is held.
    func quickPasteBadge(for slot: Int) -> String? {
        guard isQuickPasteModifierHeld,
            slot >= 1,
            slot <= 9,
            slot <= visibleRegisterSummaries.count
        else {
            return nil
        }
        return "\(quickPasteModifier.displayGlyph)\(slot)"
    }

    func quickPasteBadge(forRegisterID id: UUID) -> String? {
        guard isQuickPasteModifierHeld,
            let index = visibleRegisterSummaries.prefix(9).firstIndex(where: { $0.id == id })
        else {
            return nil
        }
        return "\(quickPasteModifier.displayGlyph)\(index + 1)"
    }

    /// Reloads the active Putboard while keeping selection when it still exists.
    func reloadRegisters() {
        let previousSelection = selectedRegisterID
        let previousIndex = previousSelection.flatMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }
        if usesLazyLoading {
            scheduleLazySummaryLoad(
                query: searchQueryStorage,
                completion: .reload(
                    previousSelection: previousSelection,
                    previousActiveIndex: previousIndex,
                    queryWasNonEmpty: !searchQueryStorage.isEmpty
                )
            )
            return
        }
        loadRegisters()
        if let selectedRegisterID,
            activeRegisterSummaries.contains(where: { $0.id == selectedRegisterID })
        {
            return
        }
        if previousSelection != nil && !searchQueryStorage.isEmpty {
            selectNeighbor(around: previousIndex)
        } else {
            setSelectedRegisterID(visibleRegisterSummaries.first?.id)
        }
    }

    func selectPrevious() {
        moveSelection(by: -1)
    }

    func selectNext() {
        moveSelection(by: 1)
    }

    func moveSelection(by delta: Int) {
        dismissPreview()
        let visible = visibleRegisterSummaries
        guard !visible.isEmpty else {
            setSelectedRegisterID(nil)
            return
        }
        let currentIndex =
            selectedRegisterID.flatMap { id in
                visible.firstIndex { $0.id == id }
            } ?? 0
        let targetIndex = min(max(currentIndex + delta, 0), visible.count - 1)
        setSelectedRegisterID(visible[targetIndex].id)
    }

    // MARK: - Viewport loading

    func loadedRegister(for id: UUID) -> LoadedRegister? {
        loadedRegisters[id]
    }

    /// Register indices intersecting the current viewport, clamped to active summaries.
    var visibleRegisterIndexRange: Range<Int> {
        clampedRange(for: visibleIndexRange, count: visibleRegisterSummaries.count)
    }

    /// Visible Register indices plus bounded adjacent overscan, clamped to active summaries.
    var preparedRegisterIndexRange: Range<Int> {
        RegisterStripViewport.preparedRange(
            for: visibleIndexRange,
            registerCount: visibleRegisterSummaries.count
        )
    }

    /// Reports the Register indices intersecting the strip's visible viewport.
    func setVisibleRange(_ range: Range<Int>) async {
        visibleIndexRange = range
        guard usesLazyLoading, !Task.isCancelled else { return }
        await loadSnapshotsForVisibleRangeIfNeeded()
    }

    private func loadSnapshotsForVisibleRangeIfNeeded() async {
        guard let loader else { return }
        viewportLoadGeneration += 1
        let viewportGeneration = viewportLoadGeneration
        let dataGeneration = registerDataGeneration
        let putboardID = activePutboardID

        while !Task.isCancelled {
            let ids = currentPreparedIDs()
            let idSet = Set(ids)
            loadedRegisters = loadedRegisters.filter { idSet.contains($0.key) }
            for request in viewportRequests.values
            where request.dataGeneration != dataGeneration
                || Set(request.ids).isDisjoint(with: idSet)
            {
                request.task.cancel()
            }

            let missingIDs = ids.filter { loadedRegisters[$0] == nil }
            guard !missingIDs.isEmpty else { return }
            let newIDs = missingIDs.filter { inFlightViewportRequests[$0] == nil }
            if !newIDs.isEmpty {
                startViewportRequest(
                    ids: newIDs,
                    dataGeneration: dataGeneration,
                    loader: loader
                )
            }

            var requests: [Int: ViewportLoadRequest] = [:]
            for id in missingIDs {
                guard let requestID = inFlightViewportRequests[id],
                    let request = viewportRequests[requestID]
                else { continue }
                requests[requestID] = request
            }
            guard !requests.isEmpty else { return }

            var shouldRetry = false
            for request in requests.values.sorted(by: { $0.id < $1.id }) {
                guard viewportGeneration == viewportLoadGeneration,
                    dataGeneration == registerDataGeneration,
                    putboardID == activePutboardID
                else {
                    return
                }
                let outcome = await request.task.value
                guard viewportGeneration == viewportLoadGeneration,
                    dataGeneration == registerDataGeneration,
                    putboardID == activePutboardID
                else {
                    return
                }
                guard request.dataGeneration == dataGeneration else {
                    if case .failed = outcome {} else { shouldRetry = true }
                    continue
                }
                switch outcome {
                case .loaded(let loaded):
                    let currentIDs = Set(currentPreparedIDs())
                    for item in loaded where currentIDs.contains(item.snapshot.id) {
                        loadedRegisters[item.snapshot.id] = item
                    }
                case .cancelled:
                    let currentIDs = Set(currentPreparedIDs())
                    let stillNeeded = currentIDs.contains { id in
                        request.ids.contains(id) && loadedRegisters[id] == nil
                    }
                    if stillNeeded {
                        shouldRetry = true
                    }
                case .failed:
                    break
                }
            }
            guard shouldRetry else { return }
        }
    }

    private func currentPreparedIDs() -> [UUID] {
        preparedRegisterIndexRange.map { visibleRegisterSummaries[$0].id }
    }

    private func startViewportRequest(
        ids: [UUID],
        dataGeneration: Int,
        loader: any RegisterLoading
    ) {
        nextViewportRequestID += 1
        let requestID = nextViewportRequestID
        let task = Task { @MainActor [weak self] in
            let outcome: ViewportLoadOutcome
            do {
                outcome = .loaded(try await loader.loadRegisters(ids: ids))
            } catch is CancellationError {
                outcome = .cancelled
            } catch {
                outcome = Task.isCancelled ? .cancelled : .failed
            }
            self?.finishViewportRequest(id: requestID)
            return outcome
        }
        let request = ViewportLoadRequest(
            id: requestID,
            dataGeneration: dataGeneration,
            ids: ids,
            task: task
        )
        viewportRequests[requestID] = request
        for id in ids {
            inFlightViewportRequests[id] = requestID
        }
    }

    private func cancelAllViewportRequests() {
        for request in viewportRequests.values {
            request.task.cancel()
        }
    }

    private func finishViewportRequest(id: Int) {
        guard let request = viewportRequests.removeValue(forKey: id) else { return }
        for registerID in request.ids where inFlightViewportRequests[registerID] == id {
            inFlightViewportRequests.removeValue(forKey: registerID)
        }
    }

    private func clampedRange(for range: Range<Int>, count: Int) -> Range<Int> {
        guard count > 0 else { return 0..<0 }
        let lower = min(max(range.lowerBound, 0), count)
        let upper = min(max(range.upperBound, lower), count)
        return lower..<upper
    }

    // MARK: - Lazy summary loading

    enum SelectionAfterSummaryLoad {
        case selectFirstVisible
        case keepSelection
        case keepSelectionAndRevealSelection
        case reload(
            previousSelection: UUID?,
            previousActiveIndex: Int?,
            queryWasNonEmpty: Bool
        )
        case restoreSelection(previousIndex: Int?, selectionRemoved: Bool)
    }

    func scheduleLazySummaryLoad(
        query: String,
        completion: SelectionAfterSummaryLoad
    ) {
        guard let loader else { return }
        pendingSummaryTask?.cancel()
        summaryLoadGeneration += 1
        let generation = summaryLoadGeneration
        let putboardID = activePutboardID
        isLoadingSummaries = true
        let task = Task { [weak self] in
            let result: RegisterSummaryList?
            do {
                result = try await loader.summaries(onPutboard: putboardID, matching: query)
            } catch {
                result = nil
            }
            guard let self, !Task.isCancelled else { return }
            await self.applyLazySummaryLoad(
                result,
                putboardID: putboardID,
                query: query,
                generation: generation,
                completion: completion
            )
        }
        pendingSummaryTask = task
    }

    private func applyLazySummaryLoad(
        _ result: RegisterSummaryList?,
        putboardID: UUID,
        query: String,
        generation: Int,
        completion: SelectionAfterSummaryLoad
    ) async {
        guard generation == summaryLoadGeneration,
            putboardID == activePutboardID,
            query == searchQueryStorage
        else {
            return
        }
        isLoadingSummaries = false
        let list = result ?? RegisterSummaryList(active: [], visible: [])
        activeRegisterSummaries = list.active
        visibleRegisterSummaries = list.visible
        loadedRegisters = [:]
        viewportLoadGeneration += 1

        switch completion {
        case .selectFirstVisible:
            setSelectedRegisterID(visibleRegisterSummaries.first?.id)
        case .keepSelection:
            break
        case .keepSelectionAndRevealSelection:
            scrollToSelectionToken += 1
        case .reload(let previousSelection, let previousActiveIndex, let queryWasNonEmpty):
            if let selectedRegisterID,
                activeRegisterSummaries.contains(where: { $0.id == selectedRegisterID })
            {
                break
            }
            if previousSelection != nil && queryWasNonEmpty {
                selectNeighbor(around: previousActiveIndex)
            } else {
                setSelectedRegisterID(visibleRegisterSummaries.first?.id)
            }
        case .restoreSelection(let previousIndex, let selectionRemoved):
            restoreSelection(afterMutatingAt: previousIndex, selectionRemoved: selectionRemoved)
        }

        await loadSnapshotsForVisibleRangeIfNeeded()
    }

    private func clearLazyRegisterData() {
        pendingSummaryTask?.cancel()
        pendingSummaryTask = nil
        summaryLoadGeneration += 1
        registerDataGeneration += 1
        viewportLoadGeneration += 1
        cancelAllViewportRequests()
        isLoadingSummaries = false
        activeRegisterSummaries = []
        visibleRegisterSummaries = []
        loadedRegisters = [:]
        visibleIndexRange = 0..<0
    }

    private func filterSummariesForQuery(_ summaries: [RegisterSummary]) -> [RegisterSummary] {
        let query = searchQueryStorage
        guard !query.isEmpty else { return summaries }
        return summaries.filter { summary in
            loadedRegisters[summary.id]?.snapshot.matchesSearch(query) ?? false
        }
    }

    // MARK: - Internal state updates for extensions

    func setPutboards(_ boards: [PutboardSnapshot]) {
        putboards = boards
    }

    func storeDidMutate() {
        onStoreMutated?()
    }

    func showNotice(_ message: String) {
        onNotice?(.notice(message: message))
    }

    func setActivePutboardID(_ id: UUID) {
        activePutboardID = id
    }

    func setEditingPutboardID(_ id: UUID?) {
        editingPutboardID = id
    }

    func setSelectedRegisterID(_ id: UUID?) {
        if previewRegisterID != id {
            dismissPreview()
        }
        selectedRegisterID = id
    }

    func resetBoardPresentationAndLoadRegisters() {
        if usesLazyLoading {
            resetBoardPresentation()
            scheduleLazySummaryLoad(query: "", completion: .selectFirstVisible)
        } else {
            loadRegisters()
            resetBoardPresentation()
        }
    }

    func resetBoardPresentation() {
        dismissPreview()
        searchQueryStorage = ""
        searchResetToken += 1
        scrollToStartToken += 1
        if usesLazyLoading {
            clearLazyRegisterData()
            setSelectedRegisterID(nil)
        } else {
            visibleRegisterSummaries = activeRegisterSummaries
            setSelectedRegisterID(visibleRegisterSummaries.first?.id)
        }
    }

    func selectNeighbor(around index: Int?) {
        guard !activeRegisterSummaries.isEmpty else {
            setSelectedRegisterID(nil)
            return
        }
        let target = min(max(index ?? 0, 0), activeRegisterSummaries.count - 1)
        setSelectedRegisterID(activeRegisterSummaries[target].id)
    }

    func restoreSelection(afterMutatingAt previousIndex: Int?, selectionRemoved: Bool) {
        if selectionRemoved {
            selectNeighbor(around: previousIndex)
            return
        }
        if let selectedRegisterID,
            activeRegisterSummaries.contains(where: { $0.id == selectedRegisterID })
        {
            return
        }
        if selectedRegisterID != nil {
            selectNeighbor(around: previousIndex)
            return
        }
        setSelectedRegisterID(visibleRegisterSummaries.first?.id)
    }

    func scheduleLazyReload(completion: SelectionAfterSummaryLoad) {
        scheduleLazySummaryLoad(query: searchQueryStorage, completion: completion)
    }

    func loadRegisters() {
        if usesLazyLoading {
            scheduleLazySummaryLoad(query: searchQueryStorage, completion: .keepSelection)
            return
        }
        guard let store else {
            loadedRegisters = [:]
            activeRegisterSummaries = []
            visibleRegisterSummaries = []
            isLoadingSummaries = false
            return
        }
        let snapshots = (try? store.registers(onPutboard: activePutboardID)) ?? []
        var loaded: [UUID: LoadedRegister] = [:]
        for snapshot in snapshots {
            let missing = fileReferences?.missingReferences(for: snapshot) ?? []
            loaded[snapshot.id] = RegisterCardPresentationBuilder.make(
                register: snapshot,
                missingReferences: missing
            )
        }
        loadedRegisters = loaded
        activeRegisterSummaries = snapshots.map { RegisterSummary(id: $0.id) }
        visibleRegisterSummaries = filterSummariesForQuery(activeRegisterSummaries)
        isLoadingSummaries = false
    }

    /// Test seam: waits for the most recently scheduled summary load (and its viewport load).
    func waitForPendingSummaryLoad() async {
        await pendingSummaryTask?.value
    }

    /// Test seam: waits for the most recently scheduled Register action.
    func waitForPendingRegisterAction() async {
        _ = await pendingRegisterActionTask?.value
    }
}
