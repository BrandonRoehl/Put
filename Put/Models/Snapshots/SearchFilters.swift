import Foundation

/// Stable identity for a Source app filter value.
///
/// A Register's Source app is identified by its bundle identifier when present,
/// otherwise by a stable fallback derived from the displayed app name. Registers
/// without either value have no identity and never match an active Source app
/// filter.
nonisolated struct SourceAppFilterID: Hashable, Sendable {
    private enum Storage: Hashable, Sendable {
        case bundleIdentifier(String)
        case displayName(String)
        case invalid
    }

    private let storage: Storage

    init(bundleID: String) {
        self.storage = .bundleIdentifier(Self.trimmed(bundleID))
    }

    init(displayName: String) {
        self.storage = .displayName(Self.trimmed(displayName))
    }

    /// Builds a filter identity for a Source app value. An invalid identity is
    /// never produced by `resolve`, so it cannot match a real Register.
    init(bundleID: String?, sourceAppName: String?) {
        if let bundle = bundleID.map(Self.trimmed), !bundle.isEmpty {
            self.storage = .bundleIdentifier(bundle)
        } else if let name = sourceAppName.map(Self.trimmed), !name.isEmpty {
            self.storage = .displayName(name)
        } else {
            self.storage = .invalid
        }
    }

    /// Resolves the filter identity for a Register's optional Source app fields.
    static func resolve(
        bundleID: String?,
        sourceAppName: String?
    ) -> SourceAppFilterID? {
        let id = SourceAppFilterID(bundleID: bundleID, sourceAppName: sourceAppName)
        return id.isValid ? id : nil
    }

    var isValid: Bool {
        if case .invalid = storage { return false }
        return true
    }

    /// The bundle identifier when this identity came from one.
    var bundleIdentifier: String? {
        if case .bundleIdentifier(let bundleID) = storage { return bundleID }
        return nil
    }

    /// The display-name fallback when this identity came from a Source app name.
    var fallbackDisplayName: String? {
        if case .displayName(let name) = storage { return name }
        return nil
    }

    /// Stable string encoding suitable for persistence or diagnostics.
    var rawValue: String {
        switch storage {
        case .bundleIdentifier(let bundleID):
            bundleID
        case .displayName(let name):
            "source-app-name:\(name)"
        case .invalid:
            ""
        }
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Capture-date preset for Search.
///
/// Presets use the supplied calendar's local day boundaries. A missing capture
/// time matches only `.any`.
nonisolated enum SearchDateFilter: String, CaseIterable, Equatable, Hashable, Sendable {
    case any
    case today
    case last7Days
    case last30Days

    var displayName: String {
        switch self {
        case .any:
            "Any Time"
        case .today:
            "Today"
        case .last7Days:
            "Last 7 Days"
        case .last30Days:
            "Last 30 Days"
        }
    }

    var isAny: Bool {
        self == .any
    }

    /// Inclusive lower bound of the local calendar-day window, or nil for `.any`.
    func lowerBound(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard self != .any else { return nil }
        let today = calendar.startOfDay(for: now)
        switch self {
        case .any:
            return nil
        case .today:
            return today
        case .last7Days:
            return calendar.date(byAdding: .day, value: -6, to: today) ?? today
        case .last30Days:
            return calendar.date(byAdding: .day, value: -29, to: today) ?? today
        }
    }

    /// Exclusive upper bound of the local calendar-day window, or nil for `.any`.
    func upperBound(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard self != .any else { return nil }
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 1, to: today)
            ?? today.addingTimeInterval(86_400)
    }

    /// Local calendar-day interval for this preset, or nil for `.any`.
    func dateInterval(
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DateInterval? {
        guard let lower = lowerBound(now: now, calendar: calendar),
            let upper = upperBound(now: now, calendar: calendar)
        else {
            return nil
        }
        return DateInterval(start: lower, end: upper)
    }

    func includes(
        captureTime: Date?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        guard self != .any else { return true }
        guard let captureTime,
            let lower = lowerBound(now: now, calendar: calendar),
            let upper = upperBound(now: now, calendar: calendar)
        else {
            return false
        }
        return captureTime >= lower && captureTime < upper
    }

    func matches(
        captureTime: Date?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        includes(captureTime: captureTime, now: now, calendar: calendar)
    }
}

/// One distinct Source app choice for the Search filter popover.
nonisolated struct SearchSourceAppOption: Equatable, Hashable, Identifiable, Sendable {
    let id: SourceAppFilterID
    let displayName: String

    /// Merges one Register's Source app fields into an option map.
    static func merge(
        bundleID: String?,
        sourceAppName: String?,
        into namesByID: inout [SourceAppFilterID: String]
    ) {
        guard let id = SourceAppFilterID.resolve(
            bundleID: bundleID,
            sourceAppName: sourceAppName
        ) else { return }
        let trimmedName = sourceAppName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate =
            trimmedName.flatMap { $0.isEmpty ? nil : $0 }
            ?? id.fallbackDisplayName
            ?? id.bundleIdentifier
            ?? id.rawValue
        guard !candidate.isEmpty else { return }
        if let existing = namesByID[id] {
            let existingIsRaw = existing == id.bundleIdentifier || existing == id.rawValue
            let candidateIsRaw = candidate == id.bundleIdentifier || candidate == id.rawValue
            if existingIsRaw && !candidateIsRaw {
                namesByID[id] = candidate
            } else if existingIsRaw == candidateIsRaw && candidate < existing {
                namesByID[id] = candidate
            }
        } else {
            namesByID[id] = candidate
        }
    }

    static func sorted(_ namesByID: [SourceAppFilterID: String]) -> [SearchSourceAppOption] {
        namesByID.map { SearchSourceAppOption(id: $0.key, displayName: $0.value) }
            .sorted { lhs, rhs in
                let comparison = lhs.displayName.localizedCaseInsensitiveCompare(
                    rhs.displayName
                )
                if comparison != .orderedSame {
                    return comparison == .orderedAscending
                }
                if lhs.displayName != rhs.displayName {
                    return lhs.displayName < rhs.displayName
                }
                return lhs.id.rawValue < rhs.id.rawValue
            }
    }

    static func options(from registers: [RegisterSnapshot]) -> [SearchSourceAppOption] {
        var namesByID: [SourceAppFilterID: String] = [:]
        for register in registers {
            merge(
                bundleID: register.sourceAppBundleID,
                sourceAppName: register.sourceAppName,
                into: &namesByID
            )
        }
        return sorted(namesByID)
    }
}

/// Session-scoped Search filter values. RegisterBin scope is never empty; resetting
/// restores the active RegisterBin and clears every other filter group.
nonisolated struct SearchFilters: Equatable, Sendable {
    var registerBinIDs: Set<UUID>
    /// Empty means all kinds.
    var kinds: Set<RegisterKind>
    /// Empty means all Source apps.
    var sourceAppFilterIDs: Set<SourceAppFilterID>
    var dateFilter: SearchDateFilter

    init(
        registerBinIDs: Set<UUID>,
        kinds: Set<RegisterKind> = [],
        sourceAppFilterIDs: Set<SourceAppFilterID> = [],
        dateFilter: SearchDateFilter = .any
    ) {
        self.registerBinIDs = registerBinIDs
        self.kinds = kinds
        self.sourceAppFilterIDs = sourceAppFilterIDs
        self.dateFilter = dateFilter
    }

    init(
        activeRegisterBinID: UUID,
        kinds: Set<RegisterKind> = [],
        sourceAppFilterIDs: Set<SourceAppFilterID> = [],
        dateFilter: SearchDateFilter = .any
    ) {
        self.init(
            registerBinIDs: [activeRegisterBinID],
            kinds: kinds,
            sourceAppFilterIDs: sourceAppFilterIDs,
            dateFilter: dateFilter
        )
    }

    var selectedRegisterBinCount: Int {
        registerBinIDs.count
    }

    var hasKindFilters: Bool {
        !kinds.isEmpty
    }

    var hasSourceAppFilters: Bool {
        !sourceAppFilterIDs.isEmpty
    }

    var hasDateFilter: Bool {
        dateFilter != .any
    }

    /// Whether any filter group besides the active RegisterBin default is active.
    var hasAdditionalFilters: Bool {
        hasKindFilters || hasSourceAppFilters || hasDateFilter
    }

    func isDefault(activeRegisterBinID: UUID) -> Bool {
        registerBinIDs == [activeRegisterBinID] && !hasAdditionalFilters
    }

    /// Number of active filter groups for the filter-button indicator/count.
    /// A changed RegisterBin scope counts as one group; each non-default kind,
    /// Source app, and date group counts as one group.
    func activeFilterGroupCount(activeRegisterBinID: UUID) -> Int {
        var count = 0
        if registerBinIDs != [activeRegisterBinID] {
            count += 1
        }
        if hasKindFilters {
            count += 1
        }
        if hasSourceAppFilters {
            count += 1
        }
        if hasDateFilter {
            count += 1
        }
        return count
    }

    mutating func reset(activeRegisterBinID: UUID) {
        registerBinIDs = [activeRegisterBinID]
        kinds = []
        sourceAppFilterIDs = []
        dateFilter = .any
    }

    /// Toggles one RegisterBin while keeping at least one RegisterBin selected.
    mutating func toggleRegisterBin(_ id: UUID) {
        if registerBinIDs.contains(id) {
            guard registerBinIDs.count > 1 else { return }
            registerBinIDs.remove(id)
        } else {
            registerBinIDs.insert(id)
        }
    }

    /// Applies an explicit checkbox value while keeping at least one RegisterBin selected.
    mutating func setRegisterBin(_ id: UUID, selected: Bool) {
        if selected {
            registerBinIDs.insert(id)
        } else if registerBinIDs.contains(id) {
            guard registerBinIDs.count > 1 else { return }
            registerBinIDs.remove(id)
        }
    }

    mutating func toggleKind(_ kind: RegisterKind) {
        if kinds.contains(kind) {
            kinds.remove(kind)
        } else {
            kinds.insert(kind)
        }
    }

    mutating func setKind(_ kind: RegisterKind, selected: Bool) {
        if selected {
            kinds.insert(kind)
        } else {
            kinds.remove(kind)
        }
    }

    mutating func toggleSourceApp(_ id: SourceAppFilterID) {
        if sourceAppFilterIDs.contains(id) {
            sourceAppFilterIDs.remove(id)
        } else {
            sourceAppFilterIDs.insert(id)
        }
    }

    mutating func setSourceApp(_ id: SourceAppFilterID, selected: Bool) {
        if selected {
            sourceAppFilterIDs.insert(id)
        } else {
            sourceAppFilterIDs.remove(id)
        }
    }

    mutating func setDateFilter(_ filter: SearchDateFilter) {
        dateFilter = filter
    }

    /// Removes RegisterBins that are not accessible and restores the active RegisterBin
    /// when the selection would otherwise become empty.
    mutating func normalize(
        accessibleRegisterBinIDs: Set<UUID>,
        activeRegisterBinID: UUID
    ) {
        registerBinIDs.formIntersection(accessibleRegisterBinIDs)
        if registerBinIDs.isEmpty, accessibleRegisterBinIDs.contains(activeRegisterBinID) {
            registerBinIDs = [activeRegisterBinID]
        }
    }

    /// Applies the non-query filter groups to a Register's lightweight fields.
    /// Empty groups are inert; missing Source app/capture time are excluded only
    /// when the corresponding filter group is active.
    func matches(
        kind: RegisterKind,
        sourceAppBundleID: String?,
        sourceAppName: String?,
        captureTime: Date?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        if !kinds.isEmpty, !kinds.contains(kind) {
            return false
        }
        if !sourceAppFilterIDs.isEmpty {
            guard
                let sourceAppID = SourceAppFilterID.resolve(
                    bundleID: sourceAppBundleID,
                    sourceAppName: sourceAppName
                ),
                sourceAppFilterIDs.contains(sourceAppID)
            else {
                return false
            }
        }
        if !dateFilter.includes(captureTime: captureTime, now: now, calendar: calendar) {
            return false
        }
        return true
    }

    /// Applies all filter groups to a Register snapshot.
    func matches(
        _ register: RegisterSnapshot,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        matches(
            kind: register.kind,
            sourceAppBundleID: register.sourceAppBundleID,
            sourceAppName: register.sourceAppName,
            captureTime: register.captureTime,
            now: now,
            calendar: calendar
        )
    }

    /// Search predicate combining the canonical query match with all active
    /// filter groups. An empty query ignores filters so normal browsing is unchanged.
    func matches(
        _ register: RegisterSnapshot,
        query: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        guard !query.isEmpty else { return true }
        return register.matchesSearch(query)
            && matches(register, now: now, calendar: calendar)
    }
}

nonisolated extension RegisterSnapshot {
    var sourceAppFilterID: SourceAppFilterID? {
        SourceAppFilterID.resolve(
            bundleID: sourceAppBundleID,
            sourceAppName: sourceAppName
        )
    }

    /// Search predicate combining query matching with all filter groups.
    /// An empty query ignores filters and matches every Register.
    func matchesSearch(
        _ query: String,
        filters: SearchFilters,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        filters.matches(self, query: query, now: now, calendar: calendar)
    }
}
