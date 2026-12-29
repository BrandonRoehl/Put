import Carbon

/// Registers global shortcuts with Carbon `RegisterEventHotKey`; no TCC permission needed.
final class GlobalHotKeyCenter {
    private static let signature: OSType = 0x5055_5448  // 'PUTH'

    private struct Entry {
        var reference: EventHotKeyRef
        var binding: HotKeyBinding
        var carbonID: UInt32
    }

    private var eventHandler: EventHandlerRef?
    private var entries: [UInt32: Entry] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var logicalIDByCarbonID: [UInt32: UInt32] = [:]
    private var nextCarbonID: UInt32 = 1

    /// Registers or atomically replaces the binding for `id`; a failed replacement leaves the
    /// previous registration active.
    @discardableResult
    func register(
        binding: HotKeyBinding,
        id: UInt32,
        action: @escaping () -> Void
    ) -> Bool {
        installHandlerIfNeeded()
        if let existing = entries[id], existing.binding == binding {
            actions[id] = action
            return true
        }
        guard let candidate = install(binding: binding) else { return false }
        if let existing = entries[id] {
            UnregisterEventHotKey(existing.reference)
            logicalIDByCarbonID[existing.carbonID] = nil
        }
        entries[id] = candidate
        logicalIDByCarbonID[candidate.carbonID] = id
        actions[id] = action
        return true
    }

    func unregister(id: UInt32) {
        if let entry = entries.removeValue(forKey: id) {
            UnregisterEventHotKey(entry.reference)
            logicalIDByCarbonID[entry.carbonID] = nil
        }
        actions[id] = nil
    }

    fileprivate func handle(carbonID: UInt32) {
        guard let logicalID = logicalIDByCarbonID[carbonID] else { return }
        actions[logicalID]?()
    }

    private func install(binding: HotKeyBinding) -> Entry? {
        let carbonID = nextCarbonID
        nextCarbonID += 1
        var reference: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: carbonID)
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &reference
        )
        guard status == noErr, let reference else { return nil }
        return Entry(reference: reference, binding: binding, carbonID: carbonID)
    }

    private func installHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handler: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else {
                    return OSStatus(eventNotHandledErr)
                }
                var hotKeyID = EventHotKeyID()
                let result = withUnsafeMutablePointer(to: &hotKeyID) { pointer in
                    GetEventParameter(
                        event,
                        EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID),
                        nil,
                        MemoryLayout<EventHotKeyID>.size,
                        nil,
                        pointer
                    )
                }
                guard result == noErr else { return result }
                let carbonID = hotKeyID.id
                let center = Unmanaged<GlobalHotKeyCenter>.fromOpaque(userData)
                    .takeUnretainedValue()
                Task {
                    center.handle(carbonID: carbonID)
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &handler
        )
        if status == noErr {
            eventHandler = handler
        }
    }
}
