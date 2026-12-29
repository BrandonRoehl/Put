import AppKit
import Carbon

/// A Carbon hotkey binding (key code plus Carbon modifier mask).
struct HotKeyBinding: Equatable, Hashable, Sendable {
    var keyCode: UInt32
    var modifiers: UInt32

    static let activatePutDefault = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_V),
        modifiers: UInt32(cmdKey | shiftKey)
    )

    static let showNextPutboardDefault = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_RightBracket),
        modifiers: UInt32(cmdKey)
    )

    static let showPreviousPutboardDefault = HotKeyBinding(
        keyCode: UInt32(kVK_ANSI_LeftBracket),
        modifiers: UInt32(cmdKey)
    )

    var displayString: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + Self.keyName(for: keyCode)
    }

    private static func keyName(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        default: return "Key \(keyCode)"
        }
    }
}

/// Registers global shortcuts with Carbon `RegisterEventHotKey`; no TCC permission needed.
@MainActor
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
                Task { @MainActor in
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
