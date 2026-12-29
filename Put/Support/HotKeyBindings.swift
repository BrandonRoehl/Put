import Carbon
import Foundation

/// Global shortcut actions with device-local persisted bindings.
enum HotKeyAction: String, CaseIterable, Sendable {
    case activatePut
    case showNextPutboard
    case showPreviousPutboard

    var displayName: String {
        switch self {
        case .activatePut: "Activate Put"
        case .showNextPutboard: "Show next Putboard"
        case .showPreviousPutboard: "Show previous Putboard"
        }
    }

    var settingKey: String {
        "hotKey.\(rawValue)"
    }

    var globalHotKeyID: UInt32 {
        switch self {
        case .activatePut: GlobalHotKeyID.activatePut
        case .showNextPutboard: GlobalHotKeyID.showNextPutboard
        case .showPreviousPutboard: GlobalHotKeyID.showPreviousPutboard
        }
    }

    var defaultBinding: HotKeyBinding {
        switch self {
        case .activatePut: .activatePutDefault
        case .showNextPutboard: .showNextPutboardDefault
        case .showPreviousPutboard: .showPreviousPutboardDefault
        }
    }
}

/// Stable Carbon hotkey IDs so multiple bindings register independently.
enum GlobalHotKeyID {
    static let activatePut: UInt32 = 1
    static let showNextPutboard: UInt32 = 2
    static let showPreviousPutboard: UInt32 = 3
    static let quickPasteBase: UInt32 = 100

    static func quickPaste(slot: Int) -> UInt32 {
        quickPasteBase + UInt32(slot - 1)
    }
}

extension HotKeyBinding {
    var settingValue: String {
        "\(keyCode),\(modifiers)"
    }

    init?(settingValue: String) {
        let parts = settingValue.split(separator: ",")
        guard parts.count == 2,
            let keyCode = UInt32(parts[0]),
            let modifiers = UInt32(parts[1])
        else {
            return nil
        }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }
}

extension PutStore {
    /// Stored binding, falling back to the default when never configured.
    /// An explicitly cleared binding is stored as an empty string and returns nil.
    func hotKeyBinding(for action: HotKeyAction) throws -> HotKeyBinding? {
        guard let raw = try setting(forKey: action.settingKey) else {
            return action.defaultBinding
        }
        guard !raw.isEmpty else { return nil }
        return HotKeyBinding(settingValue: raw)
    }

    func setHotKeyBinding(_ binding: HotKeyBinding?, for action: HotKeyAction) throws {
        try setSetting(binding?.settingValue ?? "", forKey: action.settingKey)
    }
}
