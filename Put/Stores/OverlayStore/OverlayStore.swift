import AppKit
import Foundation
import Observation

/// Presentation, Putboard, and selection state for the Putboard overlay.
///
/// The app composition injects a background `RegisterLoading` so the overlay
/// lists lightweight summaries and loads full Register payloads only for the
/// visible viewport. Previews and deterministic tests inject a local adapter
/// through the same seam. `store` remains optional for Putboard mutations and
/// store-free previews.
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var putboards: [PutboardSnapshot] = [.clipboardHistory()]
    /// Device-local locked Putboard UUIDs. Never part of canonical snapshots or CloudKit projection.
    private(set) var lockedPutboardIDs: Set<UUID> = []
    /// Session-only unlocks, cleared on every overlay dismissal.
    private(set) var sessionUnlockedPutboardIDs: Set<UUID> = []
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
    private(set) var selection = RegisterSelection.empty
    var selectedRegisterID: UUID? {
        selection.focusedID
    }
    var selectedRegisterIDs: Set<UUID> {
        selection.selectedIDs
    }
    var selectedRegisterIDsInVisibleOrder: [UUID] {
        selection.orderedSelectedIDs(in: visibleRegisterSummaries.map(\.id))
    }
    /// Every selected ID in deterministic order: visible order first, then any
    /// selected Registers hidden by Search or no longer in the visible summary.
    var orderedSelectedRegisterIDs: [UUID] {
        let visibleIDs = visibleRegisterSummaries.map(\.id)
        var ordered = selection.orderedSelectedIDs(in: visibleIDs)
        var seen = Set(ordered)
        for summary in activeRegisterSummaries
        where selectedRegisterIDs.contains(summary.id) && !seen.contains(summary.id) {
            ordered.append(summary.id)
            seen.insert(summary.id)
        }
        let remaining = selectedRegisterIDs
            .subtracting(seen)
            .sorted { $0.uuidString < $1.uuidString }
        ordered.append(contentsOf: remaining)
        return ordered
    }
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
    private(set) var searchFilters = SearchFilters(
        activePutboardID: PutboardIdentifiers.clipboardHistory
    )
    private(set) var searchSourceApps: [SearchSourceAppOption] = []

    var searchKindOptions: [RegisterKind] {
        RegisterKind.allCases
    }

    var searchSourceAppOptions: [SearchSourceAppOption] {
        searchSourceApps
    }

    var searchDateFilterOptions: [SearchDateFilter] {
        SearchDateFilter.allCases
    }

    @ObservationIgnored
    let store: (any PutStore)?

    @ObservationIgnored
    let fileReferences: (any FileReferenceServicing)?

    @ObservationIgnored
    let loader: any RegisterLoading

    @ObservationIgnored
    let unlockProvider: any PutboardUnlockProviding

    @ObservationIgnored
    var pendingUnlockTask: Task<Void, Never>?

    @ObservationIgnored
    var unlockActionGeneration = 0

    @ObservationIgnored
    let putboardAccess: any PutboardAccessProviding

    @ObservationIgnored
    private let searchNowProvider: @Sendable () -> Date

    @ObservationIgnored
    private let searchCalendar: Calendar

    @ObservationIgnored
    let dragProvider: RegisterDragProvider

    @ObservationIgnored
    private var searchSelectionBeforeSearch: UUID?

    @ObservationIgnored
    private var searchSessionDidMutate = false

    @ObservationIgnored
    private var previewPopoverWindowNumber: Int?

    @ObservationIgnored
    private var filterPopoverWindowNumber: Int?

    @ObservationIgnored
    private var summaryLoadGeneration = 0

    @ObservationIgnored
    private var pendingSourceAppsTask: Task<Void, Never>?

    @ObservationIgnored
    private var sourceAppsLoadGeneration = 0

    @ObservationIgnored
    private var loadedSourceAppsScope: [UUID]?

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
        loader: any RegisterLoading,
        unlockProvider: (any PutboardUnlockProviding)? = nil,
        putboardAccess: (any PutboardAccessProviding)? = nil,
        imageExporter: (any ImageFileExporting)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        self.store = store
        self.fileReferences = fileReferences
        self.loader = loader
        self.unlockProvider = unlockProvider ?? SystemPutboardUnlockProvider()
        self.putboardAccess = putboardAccess ?? UnrestrictedPutboardAccess()
        self.dragProvider = RegisterDragProvider(imageExporter: imageExporter)
        self.onCommit = onCommit
        self.searchNowProvider = now
        self.searchCalendar = calendar
    }

    var activePutboard: PutboardSnapshot {
        putboards.first { $0.id == activePutboardID } ?? .clipboardHistory()
    }

    /// Accessible Putboards in Putboard order for the Search filter popover.
    var searchablePutboards: [PutboardSnapshot] {
        accessiblePutboards
    }

    var selectedSearchPutboards: [PutboardSnapshot] {
        let selected = normalizedSearchPutboardIDs(searchFilters.putboardIDs)
        return accessiblePutboards.filter { selected.contains($0.id) }
    }

    var hasActiveSearchFilters: Bool {
        !searchFilters.isDefault(activePutboardID: activePutboardID)
    }

    var activeSearchFilterCount: Int {
        searchFilters.activeFilterGroupCount(activePutboardID: activePutboardID)
    }

    var selectedSearchPutboardCount: Int {
        normalizedSearchPutboardIDs(searchFilters.putboardIDs).count
    }

    /// VoiceOver summary of every active filter group for the filter button.
    var searchFilterAccessibilitySummary: String {
        var parts: [String] = []
        let putboardCount = selectedSearchPutboardCount
        parts.append(putboardCount == 1 ? "1 Putboard" : "\(putboardCount) Putboards")
        if !searchFilters.kinds.isEmpty {
            let names = RegisterKind.allCases
                .filter { searchFilters.kinds.contains($0) }
                .map(\.displayName)
            parts.append("Kinds: \(names.joined(separator: ", "))")
        }
        if !searchFilters.sourceAppFilterIDs.isEmpty {
            let count = searchFilters.sourceAppFilterIDs.count
            parts.append(count == 1 ? "1 Source app" : "\(count) Source apps")
        }
        if searchFilters.dateFilter != .any {
            parts.append("Captured: \(searchFilters.dateFilter.displayName)")
        }
        return parts.joined(separator: ", ")
    }

    func isSearchPutboardSelected(_ id: UUID) -> Bool {
        normalizedSearchPutboardIDs(searchFilters.putboardIDs).contains(id)
    }

    func isSearchKindSelected(_ kind: RegisterKind) -> Bool {
        searchFilters.kinds.contains(kind)
    }

    func isSearchSourceAppSelected(_ id: SourceAppFilterID) -> Bool {
        searchFilters.sourceAppFilterIDs.contains(id)
    }

    func isSearchDateFilterSelected(_ filter: SearchDateFilter) -> Bool {
        searchFilters.dateFilter == filter
    }

    /// Whether the current visible Search results come from more than one Putboard.
    var searchResultsSpanMultiplePutboards: Bool {
        var putboardIDs = Set<UUID>()
        for summary in visibleRegisterSummaries {
            if let id = summary.putboardID ?? loadedRegisters[summary.id]?.snapshot.putboardID {
                putboardIDs.insert(id)
            }
        }
        return putboardIDs.count > 1
    }

    /// Card context input for a visible Search result; nil for single-Putboard results.
    func putboardContext(for summary: RegisterSummary) -> RegisterCardPutboardContext? {
        guard searchResultsSpanMultiplePutboards else { return nil }
        guard
            let putboardID = summary.putboardID
                ?? loadedRegisters[summary.id]?.snapshot.putboardID,
            let board = accessiblePutboards.first(where: { $0.id == putboardID })
        else {
            return nil
        }
        return RegisterCardPutboardContext(
            putboardID: board.id,
            name: board.name,
            colorName: board.colorName
        )
    }

    func putboardContext(forRegisterID id: UUID) -> RegisterCardPutboardContext? {
        guard let summary = visibleRegisterSummaries.first(where: { $0.id == id }) else {
            return nil
        }
        return putboardContext(for: summary)
    }

    var searchQuery: String {
        get { searchQueryStorage }
        set { updateSearchQuery(newValue) }
    }

    /// Registers in the active Putboard currently loaded for the visible viewport.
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

    /// Card drag payload carrying the internal Put payload and lazy image-file export.
    /// Selected cards drag the whole visible selection; unselected cards drag only themselves.
    func dragPayload(for register: RegisterSnapshot) -> RegisterDragPayload {
        RegisterDragPayload(
            register: register,
            internalPayload: PutDragPayload.registerDrag(
                registerID: register.id,
                selectedRegisterIDs: selectedRegisterIDsInVisibleOrder
            ),
            provider: dragProvider
        )
    }

    func isRegisterSelected(_ registerID: UUID) -> Bool {
        selection.isSelected(registerID)
    }

    func isRegisterFocused(_ registerID: UUID) -> Bool {
        selection.isFocused(registerID)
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

    func setFilterPopoverWindowNumber(_ windowNumber: Int?) {
        filterPopoverWindowNumber = windowNumber
    }

    func isFilterPopoverWindowNumber(_ windowNumber: Int) -> Bool {
        filterPopoverWindowNumber == windowNumber
    }

    var activePlainTextGlyph: String? {
        isPlainTextModifierHeld ? plainTextModifier.displayGlyph : nil
    }

    var emptyState: PutboardEmptyState? {
        if isLoadingSummaries && activeRegisterSummaries.isEmpty {
            return nil
        }
        if !searchQueryStorage.isEmpty && visibleRegisterSummaries.isEmpty {
            return .noSearchResults
        }
        guard activeRegisterSummaries.isEmpty else { return nil }
        return activePutboard.isClipboardHistory ? .clipboardHistory : .customPutboard
    }

    func markPresented(preferClipboardHistory: Bool = false) {
        invalidatePendingUnlockAction()
        sessionUnlockedPutboardIDs.removeAll()
        isPresented = true
        loadPutboards(enforceActiveAccessibility: false)
        if preferClipboardHistory {
            activePutboardID = PutboardIdentifiers.clipboardHistory
            let storedLastViewed = (try? store?.lastViewedPutboardID()) ?? nil
            let storedLastViewedIsLocked: Bool
            if let storedLastViewed,
                putboards.contains(where: { $0.id == storedLastViewed })
            {
                storedLastViewedIsLocked = !isPutboardAccessible(storedLastViewed)
            } else {
                storedLastViewedIsLocked = false
            }
            if !storedLastViewedIsLocked {
                persistLastViewedPutboard(activePutboardID)
            }
        } else {
            restoreLastViewedPutboard()
        }
        isSearchFieldFocused = false
        resetBoardPresentationAndLoadRegisters()
    }

    func markDismissed() {
        invalidatePendingUnlockAction()
        sessionUnlockedPutboardIDs.removeAll()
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
        filterPopoverWindowNumber = nil
        searchQueryStorage = ""
        searchFilters = SearchFilters(putboardIDs: defaultSearchPutboardIDs())
        resetSearchSourceApps()
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        editingPutboardID = nil
        searchResetToken += 1
        scrollToStartToken += 1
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
        searchSelectionBeforeSearch = selectedRegisterID
        searchSessionDidMutate = false
        let defaultFilters = SearchFilters(putboardIDs: defaultSearchPutboardIDs())
        if searchFilters != defaultFilters {
            searchFilters = defaultFilters
            if !searchQueryStorage.isEmpty {
                scheduleLazySummaryLoad(
                    query: searchQueryStorage,
                    completion: .selectFirstVisibleAndScrollToStart
                )
            }
        }
        scheduleSearchSourceAppsLoad(force: true)
    }

    func collapseSearch() {
        dismissPreview()
        isSearchExpanded = false
        isSearchFieldFocused = false
        selection.collapseToFocus()
        filterPopoverWindowNumber = nil
        let previousSelection = searchSelectionBeforeSearch
        let shouldReload =
            searchSessionDidMutate
            || !searchQueryStorage.isEmpty
            || !searchFilters.isDefault(activePutboardID: activePutboardID)
        searchQueryStorage = ""
        searchFilters = SearchFilters(putboardIDs: defaultSearchPutboardIDs())
        resetSearchSourceApps()
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        searchResetToken += 1
        if shouldReload {
            scheduleLazySummaryLoad(
                query: "",
                completion: .restoreSearchSelection(previous: previousSelection)
            )
        } else {
            scrollToSelectionToken += 1
        }
    }

    func updateSearchQuery(_ newValue: String) {
        guard newValue != searchQueryStorage else { return }
        dismissPreview()
        selection.collapseToFocus()
        if searchQueryStorage.isEmpty && !newValue.isEmpty
            && searchFilters.isDefault(activePutboardID: activePutboardID)
        {
            searchSelectionBeforeSearch = selectedRegisterID
        }
        searchQueryStorage = newValue
        searchSessionDidMutate = true
        scheduleLazySummaryLoad(
            query: newValue,
            completion: .selectFirstVisibleAndScrollToStart
        )
    }

    func setSearchPutboardSelected(_ id: UUID, _ selected: Bool) {
        let accessible = accessiblePutboards
        guard accessible.contains(where: { $0.id == id }) else { return }
        var updated = searchFilters
        updated.putboardIDs.formIntersection(Set(accessible.map(\.id)))
        updated.setPutboard(id, selected: selected)
        updateSearchFilters(updated)
    }

    func toggleSearchPutboard(id: UUID) {
        let accessible = accessiblePutboards
        guard accessible.contains(where: { $0.id == id }) else { return }
        var updated = searchFilters
        updated.putboardIDs.formIntersection(Set(accessible.map(\.id)))
        updated.togglePutboard(id)
        updateSearchFilters(updated)
    }

    func setSearchKindSelected(_ kind: RegisterKind, _ selected: Bool) {
        var updated = searchFilters
        updated.setKind(kind, selected: selected)
        updateSearchFilters(updated)
    }

    func toggleSearchKind(_ kind: RegisterKind) {
        var updated = searchFilters
        updated.toggleKind(kind)
        updateSearchFilters(updated)
    }

    func setSearchSourceAppSelected(_ id: SourceAppFilterID, _ selected: Bool) {
        var updated = searchFilters
        updated.setSourceApp(id, selected: selected)
        updateSearchFilters(updated)
    }

    func toggleSearchSourceApp(_ id: SourceAppFilterID) {
        var updated = searchFilters
        updated.toggleSourceApp(id)
        updateSearchFilters(updated)
    }

    func setSearchDateFilter(_ filter: SearchDateFilter) {
        var updated = searchFilters
        updated.setDateFilter(filter)
        updateSearchFilters(updated)
    }

    func updateSearchDateFilter(_ filter: SearchDateFilter) {
        setSearchDateFilter(filter)
    }

    func resetSearchFilters() {
        let updated = SearchFilters(putboardIDs: defaultSearchPutboardIDs())
        updateSearchFilters(updated)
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
        let previousSelectedIDs = selectedRegisterIDs
        let previousIndex = previousSelection.flatMap { id in
            activeRegisterSummaries.firstIndex { $0.id == id }
        }
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad(force: true)
        }
        scheduleLazySummaryLoad(
            query: searchQueryStorage,
            completion: .reload(
                previousSelection: previousSelection,
                previousSelectedIDs: previousSelectedIDs,
                previousActiveIndex: previousIndex,
                queryWasNonEmpty: !searchQueryStorage.isEmpty
            )
        )
    }

    func selectPrevious() {
        moveSelection(by: -1)
    }

    func selectNext() {
        moveSelection(by: 1)
    }

    func moveSelection(by delta: Int) {
        dismissPreview()
        selection.moveFocus(
            by: delta,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
    }

    func collapseSelectionToFocus() {
        selection.collapseToFocus()
    }

    func extendSelectionPrevious() {
        extendSelection(by: -1)
    }

    func extendSelectionNext() {
        extendSelection(by: 1)
    }

    func extendSelection(by delta: Int) {
        dismissPreview()
        selection.extendRange(
            by: delta,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
    }

    func extendSelection(to registerID: UUID) {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }) else { return }
        dismissPreview()
        selection.extendRange(
            to: registerID,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
    }

    func toggleSelection(registerID: UUID) {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }) else { return }
        dismissPreview()
        selection.toggle(
            registerID,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
    }

    /// Applies context-menu targeting rules for the right-clicked card.
    @discardableResult
    func prepareContextMenu(for registerID: UUID) -> RegisterCardContextMenuTarget {
        let target = RegisterCardContextMenuTarget.resolve(
            registerID: registerID,
            selection: selection,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
        if target.selection != selection {
            dismissPreview()
            selection = target.selection
        }
        return target
    }

    func contextMenuTarget(for registerID: UUID) -> RegisterCardContextMenuTarget {
        RegisterCardContextMenuTarget.resolve(
            registerID: registerID,
            selection: selection,
            visibleIDs: visibleRegisterSummaries.map(\.id)
        )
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
        guard !Task.isCancelled else { return }
        await loadSnapshotsForVisibleRangeIfNeeded()
    }

    private func loadSnapshotsForVisibleRangeIfNeeded() async {
        guard isPutboardAccessible(activePutboardID) else { return }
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
                    putboardID == activePutboardID,
                    isPutboardAccessible(putboardID)
                else {
                    return
                }
                let outcome = await request.task.value
                guard viewportGeneration == viewportLoadGeneration,
                    dataGeneration == registerDataGeneration,
                    putboardID == activePutboardID,
                    isPutboardAccessible(putboardID)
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
        viewportRequests.removeAll()
        inFlightViewportRequests.removeAll()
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
        case selectFirstVisibleAndScrollToStart
        case keepSelection
        case keepSelectionAndRevealSelection
        case restoreSearchSelection(previous: UUID?)
        case reload(
            previousSelection: UUID?,
            previousSelectedIDs: Set<UUID>,
            previousActiveIndex: Int?,
            queryWasNonEmpty: Bool
        )
        case restoreSelection(previousIndex: Int?, selectionRemoved: Bool)
    }

    func scheduleLazySummaryLoad(
        query: String,
        completion: SelectionAfterSummaryLoad
    ) {
        let loader = self.loader
        pendingSummaryTask?.cancel()
        summaryLoadGeneration += 1
        let generation = summaryLoadGeneration
        let putboardScope = summaryPutboardIDs(for: query)
        let appliedFilters = searchFilters
        let now = searchNowProvider()
        let calendar = searchCalendar
        guard !putboardScope.isEmpty else {
            pendingSummaryTask = nil
            isLoadingSummaries = false
            activeRegisterSummaries = []
            visibleRegisterSummaries = []
            clearLazyRegisterData()
            setSelectedRegisterID(nil)
            return
        }
        isLoadingSummaries = true
        let task = Task { [weak self] in
            let result: RegisterSummaryList?
            do {
                result = try await loader.summaries(
                    onPutboards: putboardScope,
                    matching: query,
                    filters: appliedFilters,
                    now: now,
                    calendar: calendar
                )
            } catch {
                result = nil
            }
            guard let self, !Task.isCancelled else { return }
            await self.applyLazySummaryLoad(
                result,
                query: query,
                putboardScope: putboardScope,
                appliedFilters: appliedFilters,
                generation: generation,
                completion: completion
            )
        }
        pendingSummaryTask = task
    }

    private func applyLazySummaryLoad(
        _ result: RegisterSummaryList?,
        query: String,
        putboardScope: [UUID],
        appliedFilters: SearchFilters,
        generation: Int,
        completion: SelectionAfterSummaryLoad
    ) async {
        guard generation == summaryLoadGeneration,
            query == searchQueryStorage,
            query.isEmpty || appliedFilters == searchFilters,
            putboardScope == summaryPutboardIDs(for: query),
            putboardScope.allSatisfy(isPutboardAccessible)
        else {
            return
        }
        isLoadingSummaries = false
        let list = result ?? RegisterSummaryList(active: [], visible: [])
        activeRegisterSummaries = list.active
        visibleRegisterSummaries = list.visible
        registerDataGeneration += 1
        viewportLoadGeneration += 1
        cancelAllViewportRequests()
        loadedRegisters = [:]

        switch completion {
        case .selectFirstVisible:
            selectOnly(visibleRegisterSummaries.first?.id)
        case .selectFirstVisibleAndScrollToStart:
            selectOnly(visibleRegisterSummaries.first?.id)
            scrollToStartToken += 1
        case .keepSelection:
            break
        case .keepSelectionAndRevealSelection:
            scrollToSelectionToken += 1
        case .restoreSearchSelection(let previous):
            if let previous,
                activeRegisterSummaries.contains(where: { $0.id == previous })
            {
                selectOnly(previous)
            } else if let selectedRegisterID,
                activeRegisterSummaries.contains(where: { $0.id == selectedRegisterID })
            {
                selectOnly(selectedRegisterID)
            } else {
                selectOnly(visibleRegisterSummaries.first?.id)
            }
            scrollToSelectionToken += 1
        case .reload(
            let previousSelection,
            let previousSelectedIDs,
            let previousActiveIndex,
            let queryWasNonEmpty
        ):
            reconcileSelectionAfterReload(
                previousSelection: previousSelection,
                previousSelectedIDs: previousSelectedIDs,
                previousActiveIndex: previousActiveIndex,
                queryWasNonEmpty: queryWasNonEmpty
            )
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

    // MARK: - Internal state updates for extensions

    func setLockedPutboardIDs(_ ids: Set<UUID>) {
        lockedPutboardIDs = ids
    }

    func insertLockedPutboardID(_ id: UUID) {
        lockedPutboardIDs.insert(id)
    }

    func setSessionUnlockedPutboardIDs(_ ids: Set<UUID>) {
        sessionUnlockedPutboardIDs = ids
    }

    func insertSessionUnlockedPutboardID(_ id: UUID) {
        sessionUnlockedPutboardIDs.insert(id)
    }

    func removeSessionUnlockedPutboardID(_ id: UUID) {
        sessionUnlockedPutboardIDs.remove(id)
    }

    func intersectSessionUnlockedPutboardIDs(with ids: Set<UUID>) {
        sessionUnlockedPutboardIDs.formIntersection(ids)
    }

    func setPutboards(_ boards: [PutboardSnapshot]) {
        putboards = boards
        normalizeSearchFiltersAfterPutboardChange()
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
        selectOnly(id)
    }

    func selectOnly(_ id: UUID?) {
        if previewRegisterID != id {
            dismissPreview()
        }
        selection.selectOnly(id)
    }

    func resetBoardPresentationAndLoadRegisters() {
        resetBoardPresentation()
        scheduleLazySummaryLoad(query: "", completion: .selectFirstVisible)
    }

    func resetBoardPresentation() {
        dismissPreview()
        filterPopoverWindowNumber = nil
        searchQueryStorage = ""
        searchFilters = SearchFilters(putboardIDs: defaultSearchPutboardIDs())
        resetSearchSourceApps()
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        searchResetToken += 1
        scrollToStartToken += 1
        clearLazyRegisterData()
        selectOnly(nil)
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad(force: true)
        }
    }

    // MARK: - Search scope and filters

    private func defaultSearchPutboardIDs() -> Set<UUID> {
        let accessible = accessiblePutboards
        if accessible.contains(where: { $0.id == activePutboardID }) {
            return [activePutboardID]
        }
        if let first = accessible.first {
            return [first.id]
        }
        return []
    }

    private func normalizedSearchPutboardIDs(_ ids: Set<UUID>) -> Set<UUID> {
        let accessible = accessiblePutboards
        let accessibleIDs = Set(accessible.map(\.id))
        var selected = ids.intersection(accessibleIDs)
        if selected.isEmpty {
            if accessibleIDs.contains(activePutboardID) {
                selected = [activePutboardID]
            } else if let first = accessible.first {
                selected = [first.id]
            }
        }
        return selected
    }

    /// Ordered Putboard scope for a Search query. An empty query always shows the
    /// active Putboard's normal list and ignores Putboard filters.
    func summaryPutboardIDs(for query: String) -> [UUID] {
        let accessible = accessiblePutboards
        if query.isEmpty {
            if accessible.contains(where: { $0.id == activePutboardID }) {
                return [activePutboardID]
            }
            return []
        }
        let selected = accessible.compactMap { board in
            searchFilters.putboardIDs.contains(board.id) ? board.id : nil
        }
        if !selected.isEmpty { return selected }
        if accessible.contains(where: { $0.id == activePutboardID }) {
            return [activePutboardID]
        }
        return accessible.first.map { [$0.id] } ?? []
    }

    private func normalizedSearchFilters(_ proposed: SearchFilters) -> SearchFilters {
        var next = proposed
        next.putboardIDs = normalizedSearchPutboardIDs(proposed.putboardIDs)
        return next
    }

    private func updateSearchFilters(_ proposed: SearchFilters) {
        let next = normalizedSearchFilters(proposed)
        guard next != searchFilters else { return }
        let previousScope = sourceAppScopePutboardIDs()
        dismissPreview()
        if searchQueryStorage.isEmpty
            && searchFilters.isDefault(activePutboardID: activePutboardID)
        {
            searchSelectionBeforeSearch = selectedRegisterID
        }
        searchFilters = next
        searchSessionDidMutate = true
        if sourceAppScopePutboardIDs() != previousScope, isSearchExpanded {
            scheduleSearchSourceAppsLoad(force: true)
        }
        if !searchQueryStorage.isEmpty {
            scheduleLazySummaryLoad(
                query: searchQueryStorage,
                completion: .selectFirstVisibleAndScrollToStart
            )
        } else {
            setSelectedRegisterID(visibleRegisterSummaries.first?.id)
            scrollToStartToken += 1
        }
    }

    /// Re-queries the shared accessible-Putboard seam after lock/session state
    /// changes so filters and results never retain an inaccessible Putboard.
    func refreshAccessiblePutboards() {
        normalizeSearchFiltersAfterPutboardChange(reloadWhenScopeUnchanged: true)
    }

    func normalizeSearchFiltersAfterPutboardChange(
        reloadWhenScopeUnchanged: Bool = false
    ) {
        let accessible = accessiblePutboards
        let accessibleIDs = Set(accessible.map(\.id))
        var next = searchFilters.putboardIDs.intersection(accessibleIDs)
        if next.isEmpty {
            if accessibleIDs.contains(activePutboardID) {
                next = [activePutboardID]
            } else if let first = accessible.first {
                next = [first.id]
            }
        }
        if next != searchFilters.putboardIDs {
            var updated = searchFilters
            updated.putboardIDs = next
            searchFilters = updated
            if isPresented, !searchQueryStorage.isEmpty {
                scheduleLazySummaryLoad(
                    query: searchQueryStorage,
                    completion: .selectFirstVisibleAndScrollToStart
                )
            }
            if isSearchExpanded {
                scheduleSearchSourceAppsLoad(force: true)
            }
            return
        }
        if reloadWhenScopeUnchanged {
            if isPresented, !searchQueryStorage.isEmpty {
                scheduleLazySummaryLoad(
                    query: searchQueryStorage,
                    completion: .selectFirstVisibleAndScrollToStart
                )
            }
            if isSearchExpanded {
                scheduleSearchSourceAppsLoad(force: true)
            }
        }
    }

    // MARK: - Search Source app options

    private func sourceAppScopePutboardIDs() -> [UUID] {
        selectedSearchPutboards.map(\.id)
    }

    private func resetSearchSourceApps() {
        pendingSourceAppsTask?.cancel()
        pendingSourceAppsTask = nil
        sourceAppsLoadGeneration += 1
        loadedSourceAppsScope = nil
        searchSourceApps = []
    }

    private func scheduleSearchSourceAppsLoad(force: Bool) {
        guard isSearchExpanded else {
            resetSearchSourceApps()
            return
        }
        let scope = sourceAppScopePutboardIDs()
        guard !scope.isEmpty else {
            resetSearchSourceApps()
            return
        }
        if !force,
            scope == loadedSourceAppsScope,
            pendingSourceAppsTask == nil
        {
            return
        }
        pendingSourceAppsTask?.cancel()
        sourceAppsLoadGeneration += 1
        let generation = sourceAppsLoadGeneration
        loadedSourceAppsScope = nil
        let loader = self.loader
        let task = Task { [weak self] in
            let options: [SearchSourceAppOption]?
            do {
                options = try await loader.sourceApps(onPutboards: scope)
            } catch {
                options = nil
            }
            guard let self, !Task.isCancelled else { return }
            await self.applySearchSourceAppsLoad(
                options,
                scope: scope,
                generation: generation
            )
        }
        pendingSourceAppsTask = task
    }

    private func applySearchSourceAppsLoad(
        _ options: [SearchSourceAppOption]?,
        scope: [UUID],
        generation: Int
    ) async {
        guard generation == sourceAppsLoadGeneration,
            isSearchExpanded,
            scope == sourceAppScopePutboardIDs()
        else {
            return
        }
        loadedSourceAppsScope = scope
        searchSourceApps = options ?? []
        pendingSourceAppsTask = nil
    }

    func selectNeighbor(around index: Int?) {
        let activeIDs = activeRegisterSummaries.map(\.id)
        guard let targetID = neighborID(around: index, activeIDs: activeIDs) else {
            selectOnly(nil)
            return
        }
        let activeSet = Set(activeIDs)
        let retained = selectedRegisterIDs.intersection(activeSet)
        var reconciled = retained
        reconciled.insert(targetID)
        applySelectionReconciliation(reconciled, focusedID: targetID, activeIDs: activeIDs)
    }

    func restoreSelection(afterMutatingAt previousIndex: Int?, selectionRemoved: Bool) {
        let activeIDs = activeRegisterSummaries.map(\.id)
        let activeSet = Set(activeIDs)
        let retained = selectedRegisterIDs.intersection(activeSet)
        let currentFocus = selectedRegisterID
        if !selectionRemoved, let currentFocus, activeSet.contains(currentFocus) {
            var reconciled = retained
            reconciled.insert(currentFocus)
            applySelectionReconciliation(
                reconciled,
                focusedID: currentFocus,
                activeIDs: activeIDs
            )
            return
        }
        if selectionRemoved || currentFocus != nil {
            guard let neighborID = neighborID(around: previousIndex, activeIDs: activeIDs) else {
                selectOnly(nil)
                return
            }
            var reconciled = retained
            reconciled.insert(neighborID)
            applySelectionReconciliation(
                reconciled,
                focusedID: neighborID,
                activeIDs: activeIDs
            )
            return
        }
        selectOnly(visibleRegisterSummaries.first?.id)
    }

    private func reconcileSelectionAfterReload(
        previousSelection: UUID?,
        previousSelectedIDs: Set<UUID>,
        previousActiveIndex: Int?,
        queryWasNonEmpty: Bool
    ) {
        let activeIDs = activeRegisterSummaries.map(\.id)
        let activeSet = Set(activeIDs)
        let retained = previousSelectedIDs.intersection(activeSet)
        if let previousSelection, activeSet.contains(previousSelection) {
            var reconciled = retained
            reconciled.insert(previousSelection)
            applySelectionReconciliation(
                reconciled,
                focusedID: previousSelection,
                activeIDs: activeIDs
            )
            return
        }
        let fallbackID: UUID?
        if previousSelection != nil && queryWasNonEmpty {
            fallbackID = neighborID(around: previousActiveIndex, activeIDs: activeIDs)
        } else {
            fallbackID = visibleRegisterSummaries.first?.id
        }
        if retained.isEmpty {
            selectOnly(fallbackID)
            return
        }
        if let fallbackID {
            var reconciled = retained
            reconciled.insert(fallbackID)
            applySelectionReconciliation(
                reconciled,
                focusedID: fallbackID,
                activeIDs: activeIDs
            )
        } else {
            applySelectionReconciliation(retained, focusedID: nil, activeIDs: activeIDs)
        }
    }

    private func neighborID(around index: Int?, activeIDs: [UUID]) -> UUID? {
        guard !activeIDs.isEmpty else { return nil }
        let target = min(max(index ?? 0, 0), activeIDs.count - 1)
        return activeIDs[target]
    }

    private func applySelectionReconciliation(
        _ selectedIDs: Set<UUID>,
        focusedID: UUID?,
        activeIDs: [UUID]
    ) {
        let previousFocus = selectedRegisterID
        selection.reconcile(
            selectedIDs: selectedIDs,
            focusedID: focusedID,
            orderedIDs: activeIDs
        )
        if previousFocus != selection.focusedID,
            previewRegisterID != selection.focusedID
        {
            dismissPreview()
        }
    }

    func scheduleLazyReload(completion: SelectionAfterSummaryLoad) {
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad(force: true)
        }
        scheduleLazySummaryLoad(query: searchQueryStorage, completion: completion)
    }

    /// Test seam: waits for the most recently scheduled Source app options load.
    func waitForPendingSourceAppsLoad() async {
        await pendingSourceAppsTask?.value
    }

    /// Test seam: waits for the most recently scheduled summary load (and its viewport load).
    func waitForPendingSummaryLoad() async {
        await pendingSourceAppsTask?.value
        await pendingSummaryTask?.value
    }

    /// Test seam: waits for the most recently scheduled Register action.
    func waitForPendingRegisterAction() async {
        _ = await pendingRegisterActionTask?.value
    }
}
