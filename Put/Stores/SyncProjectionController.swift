import Foundation

/// Owns the optional CloudKit projection lifecycle without replacing the canonical store.
@MainActor
final class SyncProjectionController {
    private let store: any PutStore
    private let makeTransport: () throws -> any ProjectionTransport
    private var transport: (any ProjectionTransport)?

    private(set) var isEnabled = false

    init(
        store: any PutStore,
        makeTransport: @escaping () throws -> any ProjectionTransport
    ) {
        self.store = store
        self.makeTransport = makeTransport
    }

    /// Enabling uploads the full eligible snapshot; disabling stops transport only.
    func setEnabled(_ enabled: Bool) throws {
        if enabled == isEnabled {
            if enabled { try refreshFromStore() }
            return
        }
        if enabled {
            try enable()
        } else {
            disable()
        }
    }

    /// Reconciles remote projection changes into canonical, then uploads local state.
    func refreshFromStore() throws {
        guard isEnabled, let transport else { return }
        try SyncProjectionReconciler(store: store, transport: transport).sync()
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

    private func enable() throws {
        let transport = try makeTransport()
        self.transport = transport
        do {
            try SyncProjectionReconciler(store: store, transport: transport).sync()
            isEnabled = true
        } catch {
            transport.stop()
            self.transport = nil
            isEnabled = false
            throw error
        }
    }

    private func disable() {
        transport?.stop()
        transport = nil
        isEnabled = false
    }
}
