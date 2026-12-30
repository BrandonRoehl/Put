import Foundation

/// Owns the optional CloudKit projection lifecycle without replacing the canonical store.
final class SyncProjectionController {
    private let store: any PutStore
    private let makeTransport: () throws -> any ProjectionTransport
    private let converter: any ProjectionConverting
    private var transport: (any ProjectionTransport)?
    private var operationGeneration = 0

    private(set) var isEnabled = false

    init(
        store: any PutStore,
        makeTransport: @escaping () throws -> any ProjectionTransport,
        converter: any ProjectionConverting = ProjectionConverter()
    ) {
        self.store = store
        self.makeTransport = makeTransport
        self.converter = converter
    }

    /// Enabling uploads the full eligible snapshot; disabling stops transport only.
    func setEnabled(_ enabled: Bool) async throws {
        if enabled == isEnabled {
            if enabled { _ = try await refreshFromStore() }
            return
        }
        if enabled {
            try await enable()
        } else {
            disable()
        }
    }

    /// Reconciles remote projection changes into canonical, then uploads local state.
    @discardableResult
    func refreshFromStore(
        isCurrent: @escaping @MainActor () -> Bool = { true }
    ) async throws -> SyncReconciliationOutcome {
        guard isEnabled, let transport else { return .superseded }
        let generation = operationGeneration
        let reconciler = SyncProjectionReconciler(
            store: store,
            transport: transport,
            converter: converter
        )
        return try await reconciler.sync {
            isCurrent() && self.isEnabled && self.operationGeneration == generation
                && self.transport === transport
        }
    }

    /// Stops transport immediately, invalidating any in-flight reconciliation.
    func disable() {
        operationGeneration += 1
        transport?.stop()
        transport = nil
        isEnabled = false
    }

    /// Active projection state, or nil while sync is disabled.
    func projectedSnapshot() throws -> ProjectionSnapshot? {
        guard isEnabled, let transport else { return nil }
        return try transport.currentSnapshot()
    }

    /// Applies remote projected records to canonical storage by stable ID.
    func applyRemote(_ snapshot: ProjectionSnapshot) throws {
        try store.applyRemote(snapshot)
    }

    private func enable() async throws {
        let generation = operationGeneration
        let transport = try makeTransport()
        self.transport = transport
        do {
            let reconciler = SyncProjectionReconciler(
                store: store,
                transport: transport,
                converter: converter
            )
            let outcome = try await reconciler.sync {
                self.operationGeneration == generation
            }
            guard outcome == .completed, self.transport === transport,
                self.operationGeneration == generation
            else {
                if self.transport === transport {
                    transport.stop()
                    self.transport = nil
                }
                isEnabled = false
                throw CancellationError()
            }
            isEnabled = true
        } catch {
            if self.transport === transport {
                transport.stop()
                self.transport = nil
            }
            isEnabled = false
            throw error
        }
    }
}
