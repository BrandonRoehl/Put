import Foundation

/// Registers the three global shortcut actions and keeps registration in sync with persisted
/// bindings. A failed replacement keeps the previous registration active.
final class ShortcutHotKeyRegistrar {
    private let registrar: any HotKeyRegistering
    private let store: any PutStore
    private let onAction: (HotKeyAction) -> Void
    private(set) var activeBindings: [HotKeyAction: HotKeyBinding] = [:]

    init(
        registrar: any HotKeyRegistering,
        store: any PutStore,
        onAction: @escaping (HotKeyAction) -> Void
    ) {
        self.registrar = registrar
        self.store = store
        self.onAction = onAction
    }

    /// Registers every persisted binding at launch; unbound actions stay unregistered.
    func registerPersistedBindings() {
        for action in HotKeyAction.allCases {
            guard let binding = loadBinding(for: action) else {
                activeBindings[action] = nil
                continue
            }
            if register(binding, for: action) {
                activeBindings[action] = binding
            }
        }
    }

    /// Replaces the live registration for `action`. Returns false and leaves the previous
    /// working registration active when the system rejects the new combination.
    @discardableResult
    func register(_ binding: HotKeyBinding, for action: HotKeyAction) -> Bool {
        let handler = onAction
        let registered = registrar.register(
            binding: binding,
            id: action.globalHotKeyID
        ) {
            handler(action)
        }
        if registered {
            activeBindings[action] = binding
        }
        return registered
    }

    func unregister(_ action: HotKeyAction) {
        registrar.unregister(id: action.globalHotKeyID)
        activeBindings[action] = nil
    }

    /// Persists then activates a new binding; rolls registration back if saving fails.
    /// Returns nil on success, or why the binding could not be applied.
    @discardableResult
    func apply(_ binding: HotKeyBinding, for action: HotKeyAction) -> ShortcutRejection? {
        let previous = activeBindings[action]
        guard register(binding, for: action) else { return .unavailable }
        do {
            try store.setHotKeyBinding(binding, for: action)
        } catch {
            if let previous {
                _ = register(previous, for: action)
            } else {
                unregister(action)
            }
            return .saveFailed
        }
        activeBindings[action] = binding
        return nil
    }

    @discardableResult
    func clear(_ action: HotKeyAction) -> Bool {
        do {
            try store.setHotKeyBinding(nil, for: action)
        } catch {
            return false
        }
        unregister(action)
        return true
    }

    private func loadBinding(for action: HotKeyAction) -> HotKeyBinding? {
        do {
            return try store.hotKeyBinding(for: action)
        } catch {
            return action.defaultBinding
        }
    }
}
