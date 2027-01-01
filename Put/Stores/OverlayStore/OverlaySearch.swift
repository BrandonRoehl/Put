import Foundation
import Observation

/// One overlay presentation. Search never retains SwiftData models or snapshots.
@Observable
final class OverlaySearch {
    var query = ""
    var filters = SearchFilters(activeRegisterBinID: RegisterBinIdentifiers.clipboardHistory) {
        didSet {
            if filters.registerBinIDs != oldValue.registerBinIDs { invalidate() }
        }
    }
    private(set) var sourceApps: [SearchSourceAppOption] = []
    /// Last known display names for Source app filter IDs across scope changes.
    private(set) var knownSourceAppNames: [SourceAppFilterID: String] = [:]
    @ObservationIgnored private var cached: (scope: [UUID], rows: [RegisterSummary])?
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private(set) var summariesTask: Task<Void, Never>?
    @ObservationIgnored private(set) var choicesTask: Task<Void, Never>?

    private let loader: any RegisterLoading
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    init(loader: any RegisterLoading, now: @escaping @Sendable () -> Date, calendar: Calendar) {
        self.loader = loader
        self.now = now
        self.calendar = calendar
    }

    struct Scope {
        let active: UUID
        let accessible: [UUID]

        func selected(_ ids: Set<UUID>) -> [UUID] {
            let selected = accessible.filter(ids.contains)
            if !selected.isEmpty { return selected }
            if accessible.contains(active) { return [active] }
            return Array(accessible.prefix(1))
        }

        func results(for query: String, filters: SearchFilters) -> [UUID] {
            if query.isEmpty, filters.isDefault(activeRegisterBinID: active) {
                return accessible.contains(active) ? [active] : []
            }
            return selected(filters.registerBinIDs)
        }
    }

    func reset(in scope: Scope) {
        query = ""
        filters = SearchFilters(registerBinIDs: Set(scope.selected([])))
        resetChoices()
    }

    func normalized(_ proposed: SearchFilters, in scope: Scope) -> SearchFilters {
        var next = proposed
        next.registerBinIDs = Set(scope.selected(proposed.registerBinIDs))
        return next
    }

    func invalidate() {
        revision += 1
        cached = nil
    }

    func cancelSummaries() {
        invalidate()
        generation += 1
        summariesTask?.cancel()
        summariesTask = nil
    }

    func load(
        scope: [UUID], currentScope: @escaping () -> [UUID],
        deliver: @escaping (RegisterSummaryList?) async -> Void
    ) {
        summariesTask?.cancel()
        generation += 1
        let request = generation
        let version = revision
        let active = cached?.scope == scope ? cached?.rows : nil
        let date = now()
        summariesTask = Task { [weak self, loader, query, filters, calendar] in
            guard !Task.isCancelled else { return }
            let list = try? await loader.summaries(
                onRegisterBins: scope, matching: query, filters: filters,
                now: date, calendar: calendar, cachedActive: active
            )
            guard let self, !Task.isCancelled, request == generation,
                query == self.query, filters == self.filters,
                currentScope() == scope
            else { return }
            if version == revision, let list { cached = (scope, list.active) }
            await deliver(list)
        }
    }

    private func resetChoices() {
        choicesTask?.cancel()
        choicesTask = nil
        sourceApps = []
    }

    func loadChoices(scope: [UUID], currentScope: @escaping () -> [UUID]) {
        resetChoices()
        guard !scope.isEmpty else { return }
        choicesTask = Task { [weak self, loader] in
            let options = try? await loader.sourceApps(onRegisterBins: scope)
            guard let self, !Task.isCancelled, currentScope() == scope else { return }
            let loaded = options ?? []
            sourceApps = loaded
            for option in loaded {
                knownSourceAppNames[option.id] = option.displayName
            }
            choicesTask = nil
        }
    }
}
