import Foundation

/// Immutable canonical values materialized on MainActor before off-MainActor projection conversion.
nonisolated struct CanonicalProjectionSource: Equatable, Sendable {
    var registerBins: [RegisterBinSnapshot]
    var registers: [RegisterSnapshot]
    var historyCapacity: Int
    var historyCapacityUpdatedAt: Date?

    init(
        registerBins: [RegisterBinSnapshot],
        registers: [RegisterSnapshot],
        historyCapacity: Int = HistoryCapacity.defaultCount,
        historyCapacityUpdatedAt: Date? = nil
    ) {
        self.registerBins = registerBins
        self.registers = registers
        self.historyCapacity = historyCapacity
        self.historyCapacityUpdatedAt = historyCapacityUpdatedAt
    }
}

/// Off-MainActor conversion seam from canonical Sendable values to sync-safe projection values.
nonisolated protocol ProjectionConverting: Sendable {
    func convert(_ source: CanonicalProjectionSource) async throws -> ProjectionSnapshot
}

nonisolated enum ProjectionSnapshotConversion {
    static func convertSynchronously(
        _ source: CanonicalProjectionSource
    ) throws -> ProjectionSnapshot {
        try convert(source)
    }

    static func convert(
        _ source: CanonicalProjectionSource,
        beforeEachPhase: () throws -> Void = {}
    ) rethrows -> ProjectionSnapshot {
        var registers: [ProjectedRegisterSnapshot] = []
        registers.reserveCapacity(source.registers.count)
        for register in source.registers where register.isProjectionEligible {
            try beforeEachPhase()
            registers.append(ProjectedRegisterSnapshot(canonical: register))
        }
        registers.sort { StorageSnapshotSorting.projectedRegisters($0, $1) }
        try beforeEachPhase()
        return ProjectionSnapshot(
            registerBins: source.registerBins,
            registers: registers,
            historyCapacity: source.historyCapacity,
            historyCapacityUpdatedAt: source.historyCapacityUpdatedAt
        )
    }
}

/// Production converter. `@concurrent` guarantees the conversion leaves MainActor even
/// under default MainActor isolation and approachable concurrency.
nonisolated struct ProjectionConverter: ProjectionConverting {
    private let conversionObserver: (@Sendable () -> Void)?

    init(conversionObserver: (@Sendable () -> Void)? = nil) {
        self.conversionObserver = conversionObserver
    }

    @concurrent
    func convert(_ source: CanonicalProjectionSource) async throws -> ProjectionSnapshot {
        try Task.checkCancellation()
        conversionObserver?()
        return try ProjectionSnapshotConversion.convert(source) {
            try Task.checkCancellation()
        }
    }
}
