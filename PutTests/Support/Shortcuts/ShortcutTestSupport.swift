import AppKit
import Foundation
import SwiftData
import Testing

@testable import Put

/// Fake registrar that models atomic registration replacement and system rejection.
final class FakeShortcutRegistrar: HotKeyRegistering {
    private(set) var activeBindings: [UInt32: HotKeyBinding] = [:]
    private(set) var actions: [UInt32: () -> Void] = [:]
    private(set) var registerCalls: [(id: UInt32, binding: HotKeyBinding)] = []
    private(set) var unregisteredIDs: [UInt32] = []
    var failingBindings: Set<HotKeyBinding> = []
    var failingIDs: Set<UInt32> = []

    func register(
        binding: HotKeyBinding,
        id: UInt32,
        action: @escaping () -> Void
    ) -> Bool {
        registerCalls.append((id: id, binding: binding))
        if failingBindings.contains(binding) || failingIDs.contains(id) {
            return false
        }
        // Match Carbon: a combination already registered under another id is rejected.
        if activeBindings.contains(where: { $0.key != id && $0.value == binding }) {
            return false
        }
        activeBindings[id] = binding
        actions[id] = action
        return true
    }

    func unregister(id: UInt32) {
        unregisteredIDs.append(id)
        activeBindings[id] = nil
        actions[id] = nil
    }

    func fire(id: UInt32) {
        actions[id]?()
    }

    var quickPasteIDs: [UInt32] {
        activeBindings.keys.filter { $0 >= GlobalHotKeyID.quickPasteBase }.sorted()
    }
}

enum ShortcutFixtures {
    static let base = CaptureTestSupport.baseTime

    static func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    static func richRegister(
        text: String = "Hello"
    ) throws -> (RegisterSnapshot, PasteboardSnapshot) {
        let snapshot = CaptureTestSupport.snapshot(
            text: text,
            extraRepresentations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: Data("rtf".utf8)
                )
            ]
        )
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .richText,
            text: text,
            snapshotPayload: try JSONEncoder().encode(snapshot),
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        return (register, snapshot)
    }

    static func saveText(_ text: String, at offset: TimeInterval, in store: any PutStore) throws {
        let date = base.addingTimeInterval(offset)
        try store.saveRegister(
            RegisterSnapshot(
                id: UUID(),
                registerBinID: RegisterBinIdentifiers.clipboardHistory,
                kind: .text,
                text: text,
                isSyncEligible: true,
                captureTime: date,
                entryTime: date,
                updatedAt: date
            )
        )
    }

    static func makeController(
        store: OverlayStore,
        registrar: any HotKeyRegistering,
        pasteboard: FakePasteboard,
        flags: @escaping () -> NSEvent.ModifierFlags = { [] }
    ) -> OverlayController {
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        return OverlayController(
            store: store,
            menuController: AppMenuController(),
            commitExecutor: executor,
            modifierFlagsProvider: flags,
            quickPasteRegistrar: registrar
        )
    }
}
