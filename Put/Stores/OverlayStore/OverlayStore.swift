import AppKit
import Foundation
import Observation

/// Presentation, RegisterBin, and selection state for the RegisterBin overlay.
///
/// The app composition injects a background `RegisterLoading` so the overlay
/// lists lightweight summaries and loads full Register payloads only for the
/// visible viewport. Previews and deterministic tests inject a local adapter
/// through the same seam. `store` remains optional for RegisterBin mutations and
/// store-free previews.
@Observable
final class OverlayStore {
    private(set) var isPresented = false
    private(set) var registerBins: [RegisterBinSnapshot] = [.clipboardHistory()]
    /// Device-local locked RegisterBin UUIDs. Never part of canonical snapshots or CloudKit projection.
    private(set) var lockedRegisterBinIDs: Set<UUID> = []
    /// Session-only unlocks, cleared on every overlay dismissal.
    private(set) var sessionUnlockedRegisterBinIDs: Set<UUID> = []
    private(set) var activeRegisterBinID: UUID = RegisterBinIdentifiers.clipboardHistory
    private(set) var activeRegisterSummaries: [RegisterSummary] = []
    private(set) var visibleRegisterSummaries: [RegisterSummary] = [] {
        didSet {
            visibleRegisterIDs = visibleRegisterSummaries.map(\.id)
            var owners: Set<UUID> = []
            var indices = Dictionary<UUID, Int>(minimumCapacity: visibleRegisterSummaries.count)
            for (index, summary) in visibleRegisterSummaries.enumerated() {
                indices[summary.id] = indices[summary.id] ?? index
                if let owner = summary.registerBinID { owners.insert(owner) }
            }
            visibleRegisterBinOwners = owners
            visibleRegisterIndices = indices
        }
    }
    private var visibleRegisterIDs: [UUID] = []
    private var visibleRegisterBinOwners: Set<UUID> = []
    private var visibleRegisterIndices: [UUID: Int] = [:]
    private(set) var displayedRevision = 0
    private(set) var displayedSearchQuery = ""
    private var displayedScope: [UUID] = []
    private var displayedHasSearchCriteria = false
    // Dismissal drops all summaries and payloads. Keep the counts used by
    // empty-state and modifier feedback until the next presentation.
    private var dismissedRegisterCounts: (active: Int, visible: Int)?
    private(set) var isPreparingVisibleRegisters = false
    @ObservationIgnored private var viewportGeometry: (offset: CGFloat, width: CGFloat)?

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
    var focusedRegisterIndex: Int? {
        selectedRegisterID.flatMap { visibleRegisterIndices[$0] }
    }
    var selectedRegisterIDs: Set<UUID> {
        selection.selectedIDs
    }
    var selectedRegisterIDsInVisibleOrder: [UUID] {
        selection.selectedIDs
            .compactMap { id in visibleRegisterIndices[id].map { (id, $0) } }
            .sorted { $0.1 < $1.1 }
            .map { $0.0 }
    }
    /// Every selected ID in deterministic order: visible order first, then any
    /// selected Registers hidden by Search or no longer in the visible summary.
    var orderedSelectedRegisterIDs: [UUID] {
        let visibleIDs = visibleRegisterIDs
        var ordered = selection.orderedSelectedIDs(in: visibleIDs)
        var seen = Set(ordered)
        for summary in activeRegisterSummaries
        where selectedRegisterIDs.contains(summary.id) && !seen.contains(summary.id) {
            ordered.append(summary.id)
            seen.insert(summary.id)
        }
        let remaining =
            selectedRegisterIDs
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
    private(set) var editingRegisterBinID: UUID?
    private(set) var searchResetToken = 0
    private(set) var searchSeedText = ""
    private(set) var searchSeedToken = 0
    private(set) var searchFocusToken = 0
    private(set) var searchTypedTextToken = 0
    @ObservationIgnored
    private var pendingSearchTypedText = ""
    private(set) var scrollToStartToken = 0
    private(set) var scrollToSelectionToken = 0
    private let search: OverlaySearch
    var searchFilters: SearchFilters { search.filters }
    var searchSourceApps: [SearchSourceAppOption] { search.sourceApps }
    private var searchScope: OverlaySearch.Scope {
        .init(active: activeRegisterBinID, accessible: accessibleRegisterBins.map(\.id))
    }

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
    let unlockProvider: any RegisterBinUnlockProviding

    @ObservationIgnored
    var pendingUnlockTask: Task<Void, Never>?

    @ObservationIgnored
    var onAuthenticationChange: (() -> Void)?

    @ObservationIgnored
    var unlockActionGeneration = 0

    @ObservationIgnored
    let registerBinAccess: any RegisterBinAccessProviding

    @ObservationIgnored
    let dragProvider: RegisterDragProvider

    @ObservationIgnored
    private var searchSelectionBeforeSearch: UUID?

    @ObservationIgnored
    private var searchSessionDidMutate = false

    @ObservationIgnored
    private(set) var previewPopoverWindowNumber: Int?

    @ObservationIgnored
    private var filterPopoverWindowNumber: Int?
    private(set) var isFilterPopoverPresented = false
    private(set) var filterPopoverDismissToken = 0
    private(set) var isSuggestionListPresented = false
    private(set) var suggestionListDismissToken = 0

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
    var onCommit: ((RegisterSnapshot) -> Void)?

    @ObservationIgnored
    var onStoreMutated: (() -> Void)?

    @ObservationIgnored
    var onNotice: ((ToastSpec) -> Void)?

    init(
        store: (any PutStore)? = nil,
        fileReferences: (any FileReferenceServicing)? = nil,
        loader: any RegisterLoading,
        unlockProvider: (any RegisterBinUnlockProviding)? = nil,
        registerBinAccess: (any RegisterBinAccessProviding)? = nil,
        imageExporter: (any ImageFileExporting)? = nil,
        onCommit: ((RegisterSnapshot) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        self.store = store
        self.fileReferences = fileReferences
        self.loader = loader
        self.unlockProvider = unlockProvider ?? SystemRegisterBinUnlockProvider()
        self.registerBinAccess = registerBinAccess ?? UnrestrictedRegisterBinAccess()
        self.dragProvider = RegisterDragProvider(
            imageExporter: imageExporter,
            fileResolver: fileReferences?.commitFileResolver
        )
        self.onCommit = onCommit
        self.search = OverlaySearch(loader: loader, now: now, calendar: calendar)
    }

    var activeRegisterBin: RegisterBinSnapshot {
        registerBins.first { $0.id == activeRegisterBinID } ?? .clipboardHistory()
    }

    /// Accessible RegisterBins in RegisterBin order for the Search filter popover.
    var searchableRegisterBins: [RegisterBinSnapshot] {
        accessibleRegisterBins
    }

    var selectedSearchRegisterBins: [RegisterBinSnapshot] {
        let selected = normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs)
        return accessibleRegisterBins.filter { selected.contains($0.id) }
    }

    var hasActiveSearchFilters: Bool {
        !searchFilters.isDefault(activeRegisterBinID: activeRegisterBinID)
    }

    var activeSearchFilterCount: Int {
        searchFilters.activeFilterCount(activeRegisterBinID: activeRegisterBinID)
    }

    var selectedSearchRegisterBinCount: Int {
        normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs).count
    }

    /// VoiceOver summary of every active filter group for the filter button.
    var searchFilterAccessibilitySummary: String {
        var parts: [String] = []
        let registerBinCount = selectedSearchRegisterBinCount
        parts.append(registerBinCount == 1 ? "1 Bin" : "\(registerBinCount) Bins")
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

    func isSearchRegisterBinSelected(_ id: UUID) -> Bool {
        normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs).contains(id)
    }

    func isSearchKindSelected(_ kind: RegisterKind) -> Bool {
        searchFilters.kinds.contains(kind)
    }

    func isSearchSourceAppSelected(_ id: SourceAppFilterID) -> Bool {
        searchFilters.sourceAppFilterIDs.contains(id)
    }

    /// Inline chips for the Search field, derived from the active Search filters.
    /// Bins show only when the Bin scope differs from the active-Bin default.
    var searchFilterChips: [SearchFilterChip] {
        var chips: [SearchFilterChip] = []
        let defaultBins = Set(searchScope.selected([]))
        let selectedBins = normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs)
        if selectedBins != defaultBins {
            for board in selectedSearchRegisterBins {
                chips.append(
                    SearchFilterChip(value: .bin(board.id), name: board.name)
                )
            }
        }
        for kind in RegisterKind.allCases where searchFilters.kinds.contains(kind) {
            chips.append(
                SearchFilterChip(value: .kind(kind), name: kind.displayName)
            )
        }
        for id in orderedSelectedSourceAppIDs() {
            chips.append(
                SearchFilterChip(
                    value: .app(id),
                    name: searchSourceAppDisplayName(for: id)
                )
            )
        }
        return chips
    }

    /// Autocomplete choices for the typed prefix of one inline filter token.
    func searchFilterSuggestions(
        for kind: SearchFilterTokenKind,
        prefix: String,
        limit: Int = 3
    ) -> [SearchFilterSuggestion] {
        let matches: [SearchFilterSuggestion]
        switch kind {
        case .app:
            matches = searchSourceAppOptions.compactMap { option in
                guard !searchFilters.sourceAppFilterIDs.contains(option.id),
                    SearchFilterTokenParser.nameMatches(
                        name: option.displayName,
                        prefix: prefix
                    )
                else { return nil }
                return SearchFilterSuggestion(
                    value: .app(option.id),
                    name: option.displayName
                )
            }
        case .kind:
            matches = RegisterKind.allCases.compactMap { kind in
                guard !searchFilters.kinds.contains(kind),
                    SearchFilterTokenParser.nameMatches(
                        name: kind.displayName,
                        prefix: prefix
                    )
                else { return nil }
                return SearchFilterSuggestion(
                    value: .kind(kind),
                    name: kind.displayName
                )
            }
        case .bin:
            matches = searchableRegisterBins.compactMap { board in
                guard !isSearchRegisterBinSelected(board.id),
                    SearchFilterTokenParser.nameMatches(
                        name: board.name,
                        prefix: prefix
                    )
                else { return nil }
                return SearchFilterSuggestion(
                    value: .bin(board.id),
                    name: board.name
                )
            }
        }
        return Array(matches.prefix(max(0, limit)))
    }

    /// Prefix-less autocomplete across all Source apps, Register Bins, and kinds.
    func searchFilterSuggestions(
        prefix: String,
        limit: Int = 3
    ) -> [SearchFilterSuggestion] {
        var matches: [SearchFilterSuggestion] = []
        matches.append(
            contentsOf: searchFilterSuggestions(
                for: .app,
                prefix: prefix,
                limit: Int.max
            )
        )
        matches.append(
            contentsOf: searchFilterSuggestions(
                for: .bin,
                prefix: prefix,
                limit: Int.max
            )
        )
        matches.append(
            contentsOf: searchFilterSuggestions(
                for: .kind,
                prefix: prefix,
                limit: Int.max
            )
        )
        matches.sort { lhs, rhs in
            let lhsExact = nameIsExactMatch(lhs.name, prefix: prefix)
            let rhsExact = nameIsExactMatch(rhs.name, prefix: prefix)
            if lhsExact != rhsExact { return lhsExact }
            let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if comparison != .orderedSame {
                return comparison == .orderedAscending
            }
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            let lhsRank = suggestionTypeRank(lhs.value)
            let rhsRank = suggestionTypeRank(rhs.value)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            return suggestionSortKey(lhs.value) < suggestionSortKey(rhs.value)
        }
        return Array(matches.prefix(max(0, limit)))
    }

    private func nameIsExactMatch(_ name: String, prefix: String) -> Bool {
        name.compare(
            prefix,
            options: [.caseInsensitive, .diacriticInsensitive],
            range: nil,
            locale: .current
        ) == .orderedSame
    }

    private func suggestionTypeRank(_ value: SearchFilterValue) -> Int {
        switch value {
        case .app: 0
        case .bin: 1
        case .kind: 2
        }
    }

    private func suggestionSortKey(_ value: SearchFilterValue) -> String {
        switch value {
        case .app(let id): id.rawValue
        case .bin(let id): id.uuidString
        case .kind(let kind): kind.rawValue
        }
    }

    func addSearchFilterValue(_ value: SearchFilterValue) {
        switch value {
        case .app(let id):
            setSearchSourceAppSelected(id, true)
        case .kind(let kind):
            setSearchKindSelected(kind, true)
        case .bin(let id):
            addInlineRegisterBinFilter(id)
        }
    }

    func removeSearchFilterValue(_ value: SearchFilterValue) {
        switch value {
        case .app(let id):
            setSearchSourceAppSelected(id, false)
        case .kind(let kind):
            setSearchKindSelected(kind, false)
        case .bin(let id):
            removeInlineRegisterBinFilter(id)
        }
    }

    /// Inline Bin filters replace the implicit active-Bin default so the results
    /// are scoped to the chosen Bin only. Explicit multi-Bin selection still adds.
    private func addInlineRegisterBinFilter(_ id: UUID) {
        let accessible = accessibleRegisterBins
        guard accessible.contains(where: { $0.id == id }) else { return }
        let defaults = Set(searchScope.selected([]))
        let current = normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs)
        if current == defaults, !current.contains(id) {
            var updated = searchFilters
            updated.registerBinIDs = [id]
            updateSearchFilters(updated)
            return
        }
        setSearchRegisterBinSelected(id, true)
    }

    /// Removing the last explicit inline Bin filter returns to the active default.
    private func removeInlineRegisterBinFilter(_ id: UUID) {
        let defaults = Set(searchScope.selected([]))
        let current = normalizedSearchRegisterBinIDs(searchFilters.registerBinIDs)
        if current == [id], defaults != [id] {
            var updated = searchFilters
            updated.registerBinIDs = defaults
            updateSearchFilters(updated)
            return
        }
        setSearchRegisterBinSelected(id, false)
    }

    func searchSourceAppDisplayName(for id: SourceAppFilterID) -> String {
        if let name = search.knownSourceAppNames[id] {
            return name
        }
        if let option = searchSourceAppOptions.first(where: { $0.id == id }) {
            return option.displayName
        }
        return id.fallbackDisplayName ?? id.bundleIdentifier ?? id.rawValue
    }

    private func orderedSelectedSourceAppIDs() -> [SourceAppFilterID] {
        let selected = searchFilters.sourceAppFilterIDs
        guard !selected.isEmpty else { return [] }
        let ordered = searchSourceAppOptions.map(\.id).filter(selected.contains)
        let remaining = selected.subtracting(ordered).sorted { $0.rawValue < $1.rawValue }
        return ordered + remaining
    }

    func isSearchDateFilterSelected(_ filter: SearchDateFilter) -> Bool {
        searchFilters.dateFilter == filter
    }

    /// Whether the current visible Search results come from more than one RegisterBin.
    var searchResultsSpanMultipleRegisterBins: Bool {
        if visibleRegisterBinOwners.count > 1 { return true }
        let loadedOwners = Set(loadedRegisters.values.compactMap(\.snapshot.registerBinID))
        return visibleRegisterBinOwners.union(loadedOwners).count > 1
    }

    /// Card context input for a visible Search result; nil for single-RegisterBin results.
    func registerBinContext(for summary: RegisterSummary) -> RegisterCardRegisterBinContext? {
        guard searchResultsSpanMultipleRegisterBins else { return nil }
        guard
            let registerBinID = summary.registerBinID
                ?? loadedRegisters[summary.id]?.snapshot.registerBinID,
            let board = accessibleRegisterBins.first(where: { $0.id == registerBinID })
        else {
            return nil
        }
        return RegisterCardRegisterBinContext(
            registerBinID: board.id,
            name: board.name,
            colorName: board.colorName
        )
    }

    func registerBinContext(forRegisterID id: UUID) -> RegisterCardRegisterBinContext? {
        guard let index = visibleRegisterIndices[id] else { return nil }
        return registerBinContext(for: visibleRegisterSummaries[index])
    }

    var searchQuery: String {
        get { search.query }
        set { updateSearchQuery(newValue) }
    }

    var hasSearchCriteria: Bool {
        !search.query.isEmpty || hasActiveSearchFilters
    }

    /// Registers in the active RegisterBin currently loaded for the visible viewport.
    var registers: [RegisterSnapshot] {
        activeRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
    }

    /// Registers in the active RegisterBin matching the current query, in order.
    var visibleRegisters: [RegisterSnapshot] {
        visibleRegisterSummaries.compactMap { loadedRegisters[$0.id]?.snapshot }
    }

    var filteredRegisters: [RegisterSnapshot] {
        visibleRegisters
    }

    var isEditingRegisterBinName: Bool {
        editingRegisterBinID != nil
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

    func setFilterPopoverWindowNumber(_ windowNumber: Int?) {
        filterPopoverWindowNumber = windowNumber
    }

    func isFilterPopoverWindowNumber(_ windowNumber: Int) -> Bool {
        filterPopoverWindowNumber == windowNumber
    }

    func setFilterPopoverPresented(_ presented: Bool) {
        isFilterPopoverPresented = presented
    }

    func dismissFilterPopover() {
        isFilterPopoverPresented = false
        filterPopoverDismissToken += 1
    }

    func setSuggestionListPresented(_ presented: Bool) {
        isSuggestionListPresented = presented
    }

    func dismissSuggestionList() {
        isSuggestionListPresented = false
        suggestionListDismissToken += 1
    }

    func displayedRegister(for id: UUID) -> LoadedRegister? {
        guard isPresented, let index = visibleRegisterIndices[id],
            let loaded = loadedRegisters[id]
        else { return nil }
        let snapshotOwner = loaded.snapshot.registerBinID ?? RegisterBinIdentifiers.clipboardHistory
        if let summaryOwner = visibleRegisterOwner(at: index), summaryOwner != snapshotOwner,
            !isRegisterBinAccessible(summaryOwner)
        {
            return nil
        }
        return isRegisterBinAccessible(snapshotOwner) ? loaded : nil
    }

    func dragPayload(forRegisterID id: UUID) -> RegisterDragPayload? {
        displayedRegister(for: id).map { dragPayload(for: $0.snapshot) }
    }

    var activePlainTextGlyph: String? {
        guard !alwaysPastePlainText, isPlainTextModifierHeld else { return nil }
        return "character.text.justify"
    }

    var emptyState: RegisterBinEmptyState? {
        if (isLoadingSummaries || isPreparingVisibleRegisters) && activeRegisterSummaries.isEmpty {
            return nil
        }
        if displayedHasSearchCriteria && visibleRegisterSummaries.isEmpty {
            return .noSearchResults
        }
        guard (dismissedRegisterCounts?.active ?? activeRegisterSummaries.count) == 0 else {
            return nil
        }
        return activeRegisterBin.isClipboardHistory ? .clipboardHistory : .customRegisterBin
    }

    func markPresented(preferClipboardHistory: Bool = false) {
        invalidatePendingUnlockAction()
        sessionUnlockedRegisterBinIDs.removeAll()
        isFilterPopoverPresented = false
        isSuggestionListPresented = false
        dismissedRegisterCounts = nil
        isPresented = true
        loadRegisterBins(enforceActiveAccessibility: false)
        if preferClipboardHistory {
            activeRegisterBinID = RegisterBinIdentifiers.clipboardHistory
            let storedLastViewed = (try? store?.lastViewedRegisterBinID()) ?? nil
            let storedLastViewedIsLocked: Bool
            if let storedLastViewed,
                registerBins.contains(where: { $0.id == storedLastViewed })
            {
                storedLastViewedIsLocked = !isRegisterBinAccessible(storedLastViewed)
            } else {
                storedLastViewedIsLocked = false
            }
            if !storedLastViewedIsLocked {
                persistLastViewedRegisterBin(activeRegisterBinID)
            }
        } else {
            restoreLastViewedRegisterBin()
        }
        isSearchFieldFocused = false
        resetBoardPresentationAndLoadRegisters()
    }

    func markDismissed() {
        invalidatePendingUnlockAction()
        sessionUnlockedRegisterBinIDs.removeAll()
        if isPresented {
            dismissedRegisterCounts = (
                active: activeRegisterSummaries.count, visible: visibleRegisterSummaries.count
            )
        }
        isPresented = false
        dismissPreview()
        setSelectedRegisterID(nil)
        isPlainTextModifierHeld = false
        isQuickPasteModifierHeld = false
        isSearchExpanded = false
        isSearchFieldFocused = false
        pendingSearchTypedText = ""
        filterPopoverWindowNumber = nil
        isFilterPopoverPresented = false
        isSuggestionListPresented = false
        pendingSearchTypedText = ""
        search.reset(in: searchScope)
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        editingRegisterBinID = nil
        searchResetToken += 1
        scrollToStartToken += 1
        clearLazyRegisterData()
        viewportGeometry = nil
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

    func expandSearch(seedText: String = "") {
        dismissPreview()
        isSearchExpanded = true
        isSearchFieldFocused = true
        searchSelectionBeforeSearch = selectedRegisterID
        searchSessionDidMutate = false
        var needsSummaryLoad = false
        let defaultFilters = SearchFilters(registerBinIDs: defaultSearchRegisterBinIDs())
        if searchFilters != defaultFilters {
            search.filters = defaultFilters
            needsSummaryLoad = true
        }
        if !seedText.isEmpty {
            search.query = seedText
            searchSeedText = seedText
            searchSeedToken += 1
            searchSessionDidMutate = true
            needsSummaryLoad = true
        }
        if needsSummaryLoad {
            scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
        }
        scheduleSearchSourceAppsLoad()
    }

    func collapseSearch() {
        dismissPreview()
        pendingSearchTypedText = ""
        isSearchExpanded = false
        isSearchFieldFocused = false
        selection.collapseToFocus()
        filterPopoverWindowNumber = nil
        let previousSelection = searchSelectionBeforeSearch
        let shouldReload = searchSessionDidMutate || hasSearchCriteria
        search.reset(in: searchScope)
        searchSeedText = ""
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        searchResetToken += 1
        if shouldReload {
            scheduleLazySummaryLoad(
                completion: .restoreSearchSelection(previous: previousSelection))
        } else {
            scrollToSelectionToken += 1
        }
    }

    func updateSearchQuery(_ newValue: String) {
        guard newValue != search.query else { return }
        dismissPreview()
        selection.collapseToFocus()
        if !hasSearchCriteria && !newValue.isEmpty {
            searchSelectionBeforeSearch = selectedRegisterID
        }
        search.query = newValue
        searchSessionDidMutate = true
        scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
    }

    func setSearchRegisterBinSelected(_ id: UUID, _ selected: Bool) {
        let accessible = accessibleRegisterBins
        guard accessible.contains(where: { $0.id == id }) else { return }
        var updated = searchFilters
        updated.registerBinIDs.formIntersection(Set(accessible.map(\.id)))
        updated.setRegisterBin(id, selected: selected)
        updateSearchFilters(updated)
    }

    func toggleSearchRegisterBin(id: UUID) {
        let accessible = accessibleRegisterBins
        guard accessible.contains(where: { $0.id == id }) else { return }
        var updated = searchFilters
        updated.registerBinIDs.formIntersection(Set(accessible.map(\.id)))
        updated.toggleRegisterBin(id)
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
        updateSearchFilters(SearchFilters(registerBinIDs: defaultSearchRegisterBinIDs()))
    }

    func setSearchFieldFocused(_ focused: Bool) {
        isSearchFieldFocused = focused
    }

    func requestSearchFieldFocus() {
        searchFocusToken += 1
    }

    func queueSearchTypedText(_ text: String) {
        pendingSearchTypedText += text
        searchTypedTextToken += 1
    }

    func takePendingSearchTypedText() -> String {
        let text = pendingSearchTypedText
        pendingSearchTypedText = ""
        return text
    }

    /// Quick Paste badge for a 1-based visible slot, only while its modifier is held.
    func quickPasteBadge(for slot: Int) -> String? {
        guard isQuickPasteModifierHeld,
            slot >= 1,
            slot <= 9,
            slot <= (dismissedRegisterCounts?.visible ?? visibleRegisterSummaries.count)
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

    /// Reloads the active RegisterBin while keeping selection when it still exists.
    func reloadRegisters(preservingPreview: Bool = false) {
        // Capture and Sync also notify us while closed. Opening always reloads.
        guard isPresented else { return }
        search.invalidate()
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad()
        }
        scheduleLazySummaryLoad(
            completion: .reload(
                hadSearchCriteria: hasSearchCriteria,
                preservingPreview: preservingPreview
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
        guard !visibleRegisterIDs.isEmpty else {
            selection.clear()
            return
        }
        let target = min(max((focusedRegisterIndex ?? 0) + delta, 0), visibleRegisterIDs.count - 1)
        selection.selectOnly(visibleRegisterIDs[target])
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
            visibleIDs: visibleRegisterIDs
        )
    }

    func extendSelection(to registerID: UUID) {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }) else { return }
        dismissPreview()
        selection.extendRange(
            to: registerID,
            visibleIDs: visibleRegisterIDs
        )
    }

    func selectRegister(registerID: UUID) {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }) else { return }
        dismissPreview()
        selection.selectOnly(registerID)
    }

    func toggleSelection(registerID: UUID) {
        guard visibleRegisterSummaries.contains(where: { $0.id == registerID }) else { return }
        dismissPreview()
        selection.toggle(
            registerID,
            visibleIDs: visibleRegisterIDs
        )
    }

    /// Applies context-menu targeting rules for the right-clicked card.
    @discardableResult
    func prepareContextMenu(for registerID: UUID) -> RegisterCardContextMenuTarget {
        let target = RegisterCardContextMenuTarget.resolve(
            registerID: registerID,
            selection: selection,
            visibleIDs: visibleRegisterIDs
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
            visibleIDs: visibleRegisterIDs
        )
    }

    // MARK: - Viewport loading

    func loadedRegister(for id: UUID) -> LoadedRegister? {
        guard isPresented, let loaded = loadedRegisters[id],
            isRegisterAccessible(loaded.snapshot)
        else { return nil }
        return loaded
    }

    func isRegisterAccessible(_ snapshot: RegisterSnapshot) -> Bool {
        isRegisterBinAccessible(snapshot.registerBinID ?? RegisterBinIdentifiers.clipboardHistory)
    }

    func isVisibleRegister(_ id: UUID) -> Bool {
        guard let index = visibleRegisterIndices[id] else { return false }
        return visibleRegisterOwner(at: index).map(isRegisterBinAccessible) ?? true
    }

    private func visibleRegisterOwner(at index: Int) -> UUID? {
        visibleRegisterSummaries[index].registerBinID
            ?? (displayedScope.count == 1 ? displayedScope.first : nil)
    }

    func updateViewportGeometry(offset: CGFloat, width: CGFloat) {
        viewportGeometry = (offset, width)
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
        guard isPresented, !Task.isCancelled else { return }
        visibleIndexRange = range
        if isPreparingVisibleRegisters {
            retainDisplayedViewport()
            return
        }
        await loadSnapshotsForVisibleRangeIfNeeded()
    }

    private func retainDisplayedViewport() {
        let visibleIDs = Set(visibleRegisterSummaries[visibleRegisterIndexRange].map(\.id))
        loadedRegisters = loadedRegisters.filter { visibleIDs.contains($0.key) }
    }

    private func loadSnapshotsForVisibleRangeIfNeeded(skipping attemptedIDs: Set<UUID> = []) async {
        guard isRegisterBinAccessible(activeRegisterBinID) else { return }
        viewportLoadGeneration += 1
        let viewportGeneration = viewportLoadGeneration
        let dataGeneration = registerDataGeneration
        let registerBinID = activeRegisterBinID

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

            let missingIDs = ids.filter { loadedRegisters[$0] == nil && !attemptedIDs.contains($0) }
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
                    registerBinID == activeRegisterBinID,
                    isRegisterBinAccessible(registerBinID)
                else {
                    return
                }
                let outcome = await request.task.value
                guard viewportGeneration == viewportLoadGeneration,
                    dataGeneration == registerDataGeneration,
                    registerBinID == activeRegisterBinID,
                    isRegisterBinAccessible(registerBinID)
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
                    for item in loaded where currentIDs.contains(item.snapshot.id)
                        && isRegisterAccessible(item.snapshot)
                    {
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

    @discardableResult
    private func startViewportRequest(
        ids: [UUID],
        dataGeneration: Int,
        loader: any RegisterLoading
    ) -> ViewportLoadRequest {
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
        return request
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
        case selectFirstVisibleAndScrollToStart
        case keepSelection
        case keepSelectionAndRevealSelection
        case restoreSearchSelection(previous: UUID?)
        case reload(hadSearchCriteria: Bool, preservingPreview: Bool)
        case restoreSelection(previousIndex: Int?, selectionRemoved: Bool)
    }

    private func scheduleLazySummaryLoad(completion: SelectionAfterSummaryLoad) {
        if isPreparingVisibleRegisters {
            // The previous query's visible batch can still complete after cancellation.
            registerDataGeneration += 1
            cancelAllViewportRequests()
            isPreparingVisibleRegisters = false
        }
        let query = search.query
        let scope = summaryRegisterBinIDs(for: query)
        guard !scope.isEmpty else {
            clearLazyRegisterData()
            setSelectedRegisterID(nil)
            return
        }
        isLoadingSummaries = true
        search.load(scope: scope) { [weak self] in
            self?.summaryRegisterBinIDs(for: query) ?? []
        } deliver: { [weak self] result in
            await self?.applyLazySummaryLoad(result, scope: scope, completion: completion)
        }
    }

    private func applyLazySummaryLoad(
        _ result: RegisterSummaryList?, scope: [UUID], completion: SelectionAfterSummaryLoad
    ) async {
        isLoadingSummaries = false
        let list = result ?? RegisterSummaryList(active: [], visible: [])
        let previousPreviewSummary: RegisterSummary?
        if case .reload(_, true) = completion, let previewRegisterID {
            previousPreviewSummary = visibleRegisterSummaries.first { $0.id == previewRegisterID }
        } else {
            previousPreviewSummary = nil
        }
        registerDataGeneration += 1
        viewportLoadGeneration += 1
        let generation = registerDataGeneration
        cancelAllViewportRequests()

        var range = replacementVisibleRange(in: list.visible, completion: completion)
        var prepared: [UUID: LoadedRegister] = [:]
        var attemptedIDs: Set<UUID> = []

        while true {
            let preparedRange = RegisterStripViewport.preparedRange(
                for: range, registerCount: list.visible.count
            )
            let preparedIDs = Set(list.visible[preparedRange].map(\.id))
            prepared = prepared.filter { preparedIDs.contains($0.key) }
            attemptedIDs.formIntersection(preparedIDs)
            // A clipboard capture can refresh the list while a popover stays open.
            if let summary = previousPreviewSummary, list.visible[preparedRange].contains(summary),
                let loaded = loadedRegister(for: summary.id)
            {
                prepared[summary.id] = loaded
            }
            let missingIDs = list.visible[range].map(\.id).filter {
                prepared[$0] == nil && !attemptedIDs.contains($0)
            }
            guard !missingIDs.isEmpty else { break }
            attemptedIDs.formUnion(missingIDs)

            if !isPreparingVisibleRegisters {
                isPreparingVisibleRegisters = true
                retainDisplayedViewport()
            }
            let request = startViewportRequest(
                ids: missingIDs, dataGeneration: generation, loader: loader
            )
            let outcome = await request.task.value
            guard !Task.isCancelled, isPresented, generation == registerDataGeneration,
                summaryRegisterBinIDs(for: search.query) == scope
            else { return }
            if case .loaded(let loaded) = outcome {
                let requestedIDs = Set(missingIDs)
                for item in loaded where requestedIDs.contains(item.snapshot.id)
                    && isRegisterAccessible(item.snapshot)
                {
                    prepared[item.snapshot.id] = item
                }
            }
            range = replacementVisibleRange(in: list.visible, completion: completion)
        }
        let previousSelection = selectedRegisterID
        let previousSelectedIDs = selectedRegisterIDs
        let previousActiveIndex: Int?
        if case .reload(let hadSearchCriteria, _) = completion, hadSearchCriteria,
            let previousSelection
        {
            previousActiveIndex = activeRegisterSummaries.firstIndex { $0.id == previousSelection }
        } else {
            previousActiveIndex = nil
        }
        // One synchronous adoption keeps selection, drag, Quick Paste, and rendering on the
        // same revision. Failed or absent visible payloads use the existing placeholders.
        isPreparingVisibleRegisters = false
        visibleIndexRange = range
        activeRegisterSummaries = list.active
        visibleRegisterSummaries = list.visible
        displayedScope = scope
        displayedHasSearchCriteria = hasSearchCriteria
        displayedSearchQuery = search.query
        displayedRevision += 1
        invalidateRegisterAction()
        if previousPreviewSummary == nil { dismissPreview() }
        loadedRegisters = prepared

        switch completion {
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
        case .reload(let hadSearchCriteria, _):
            reconcileSelectionAfterReload(
                previousSelection: previousSelection,
                previousSelectedIDs: previousSelectedIDs,
                previousActiveIndex: previousActiveIndex,
                hadSearchCriteria: hadSearchCriteria
            )
        case .restoreSelection(let previousIndex, let selectionRemoved):
            restoreSelection(afterMutatingAt: previousIndex, selectionRemoved: selectionRemoved)
        }

        await loadSnapshotsForVisibleRangeIfNeeded(skipping: attemptedIDs)
    }

    private func replacementVisibleRange(
        in summaries: [RegisterSummary], completion: SelectionAfterSummaryLoad
    ) -> Range<Int> {
        guard !summaries.isEmpty else { return 0..<0 }
        let startsAtBeginning: Bool
        switch completion {
        case .selectFirstVisibleAndScrollToStart:
            startsAtBeginning = true
        default:
            startsAtBeginning = false
        }
        if let geometry = viewportGeometry, geometry.width > 0 {
            var offset = startsAtBeginning ? 0 : RegisterStripViewport.clampedContentOffset(
                geometry.offset, viewportWidth: geometry.width, registerCount: summaries.count
            )
            if let index = replacementFocusRevealIndex(in: summaries, completion: completion) {
                offset = RegisterStripViewport.offsetRevealingCard(
                    at: index, contentOffsetX: offset, viewportWidth: geometry.width
                )
            }
            let range = RegisterStripViewport.visibleRange(
                contentOffsetX: offset, viewportWidth: geometry.width, registerCount: summaries.count
            )
            if !range.isEmpty { return range }
            return 0..<1
        }
        if startsAtBeginning {
            return 0..<min(visibleIndexRange.count, summaries.count)
        }
        return clampedRange(for: visibleIndexRange, count: summaries.count)
    }

    private func replacementFocusRevealIndex(
        in summaries: [RegisterSummary], completion: SelectionAfterSummaryLoad
    ) -> Int? {
        let focus = selectedRegisterID
        switch completion {
        case .restoreSearchSelection(let previous):
            return previous.flatMap { id in summaries.firstIndex { $0.id == id } }
                ?? focus.flatMap { id in summaries.firstIndex { $0.id == id } }
                ?? summaries.startIndex
        case .reload(let hadSearchCriteria, _):
            let currentIndex = focusedRegisterIndex
            if let currentIndex, summaries.indices.contains(currentIndex),
                summaries[currentIndex].id == focus
            {
                return nil
            }
            let nextIndex = focus.flatMap { id in summaries.firstIndex { $0.id == id } }
                ?? (hadSearchCriteria ? nil : summaries.startIndex)
            return nextIndex == currentIndex ? nil : nextIndex
        default:
            return nil
        }
    }

    private func clearLazyRegisterData() {
        search.cancelSummaries()
        registerDataGeneration += 1
        viewportLoadGeneration += 1
        cancelAllViewportRequests()
        isLoadingSummaries = false
        isPreparingVisibleRegisters = false
        displayedScope = []
        displayedHasSearchCriteria = false
        displayedSearchQuery = ""
        displayedRevision += 1
        invalidateRegisterAction()
        activeRegisterSummaries = []
        visibleRegisterSummaries = []
        loadedRegisters = [:]
        visibleIndexRange = 0..<0
    }

    private func invalidateRegisterAction() {
        pendingRegisterActionTask?.cancel()
        pendingRegisterActionTask = nil
        registerActionGeneration += 1
    }

    // MARK: - Internal state updates for extensions

    func setLockedRegisterBinIDs(_ ids: Set<UUID>) {
        lockedRegisterBinIDs = ids
    }

    func insertLockedRegisterBinID(_ id: UUID) {
        lockedRegisterBinIDs.insert(id)
    }

    func setSessionUnlockedRegisterBinIDs(_ ids: Set<UUID>) {
        sessionUnlockedRegisterBinIDs = ids
    }

    func insertSessionUnlockedRegisterBinID(_ id: UUID) {
        sessionUnlockedRegisterBinIDs.insert(id)
    }

    func removeSessionUnlockedRegisterBinID(_ id: UUID) {
        sessionUnlockedRegisterBinIDs.remove(id)
    }

    func intersectSessionUnlockedRegisterBinIDs(with ids: Set<UUID>) {
        sessionUnlockedRegisterBinIDs.formIntersection(ids)
    }

    func setRegisterBins(_ boards: [RegisterBinSnapshot]) {
        let previous = sourceAppScopeRegisterBinIDs()
        registerBins = boards
        normalizeSearchFiltersAfterRegisterBinChange(
            reloadWhenScopeUnchanged: previous != sourceAppScopeRegisterBinIDs()
        )
    }

    func storeDidMutate() {
        search.invalidate()
        onStoreMutated?()
    }

    func showNotice(_ message: String) {
        onNotice?(.notice(message: message))
    }

    func setActiveRegisterBinID(_ id: UUID) {
        activeRegisterBinID = id
    }

    func setEditingRegisterBinID(_ id: UUID?) {
        editingRegisterBinID = id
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
        scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
    }

    func resetBoardPresentation() {
        dismissPreview()
        filterPopoverWindowNumber = nil
        isFilterPopoverPresented = false
        isSuggestionListPresented = false
        search.reset(in: searchScope)
        searchSelectionBeforeSearch = nil
        searchSessionDidMutate = false
        searchResetToken += 1
        scrollToStartToken += 1
        clearLazyRegisterData()
        selectOnly(nil)
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad()
        }
    }

    // MARK: - Search scope and filters

    private func defaultSearchRegisterBinIDs() -> Set<UUID> {
        normalizedSearchRegisterBinIDs([])
    }

    private func normalizedSearchRegisterBinIDs(_ ids: Set<UUID>) -> Set<UUID> {
        Set(searchScope.selected(ids))
    }

    func summaryRegisterBinIDs(for query: String) -> [UUID] {
        searchScope.results(for: query, filters: searchFilters)
    }

    private func updateSearchFilters(_ proposed: SearchFilters) {
        let next = search.normalized(proposed, in: searchScope)
        guard next != searchFilters else { return }
        let previousScope = sourceAppScopeRegisterBinIDs()
        dismissPreview()
        if !hasSearchCriteria {
            searchSelectionBeforeSearch = selectedRegisterID
        }
        search.filters = next
        searchSessionDidMutate = true
        if sourceAppScopeRegisterBinIDs() != previousScope, isSearchExpanded {
            scheduleSearchSourceAppsLoad()
        }
        scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
    }

    /// Re-queries the shared accessible-RegisterBin seam after lock/session state
    /// changes so filters and results never retain an inaccessible RegisterBin.
    func refreshAccessibleRegisterBins() {
        normalizeSearchFiltersAfterRegisterBinChange(reloadWhenScopeUnchanged: true)
    }

    func normalizeSearchFiltersAfterRegisterBinChange(
        reloadWhenScopeUnchanged: Bool = false
    ) {
        let accessibleIDs = accessibleRegisterBinIDs
        let lostDisplayedAccess = displayedScope.contains { !accessibleIDs.contains($0) }
        if lostDisplayedAccess {
            clearLazyRegisterData()
            selectOnly(nil)
        }
        search.invalidate()
        let next = search.normalized(searchFilters, in: searchScope)
        guard next != searchFilters || reloadWhenScopeUnchanged || lostDisplayedAccess else { return }
        let hadSearchCriteria = hasSearchCriteria
        search.filters = next
        if isPresented, hadSearchCriteria || hasSearchCriteria || lostDisplayedAccess {
            scheduleLazySummaryLoad(completion: .selectFirstVisibleAndScrollToStart)
        }
        if isSearchExpanded { scheduleSearchSourceAppsLoad() }
    }

    private func sourceAppScopeRegisterBinIDs() -> [UUID] {
        searchScope.selected(searchFilters.registerBinIDs)
    }

    private func scheduleSearchSourceAppsLoad() {
        search.loadChoices(scope: sourceAppScopeRegisterBinIDs()) { [weak self] in
            self?.sourceAppScopeRegisterBinIDs() ?? []
        }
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
        hadSearchCriteria: Bool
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
        if previousSelection != nil && hadSearchCriteria {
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
        search.invalidate()
        if isSearchExpanded {
            scheduleSearchSourceAppsLoad()
        }
        scheduleLazySummaryLoad(completion: completion)
    }

    /// Test seam: waits for the most recently scheduled Source app options load.
    func waitForPendingSourceAppsLoad() async {
        await search.choicesTask?.value
    }

    /// Test seam: waits for the most recently scheduled summary load (and its viewport load).
    func waitForPendingSummaryLoad() async {
        await search.choicesTask?.value
        await search.summariesTask?.value
    }

    /// Test seam: waits for the most recently scheduled Register action.
    func waitForPendingRegisterAction() async {
        _ = await pendingRegisterActionTask?.value
    }
}
