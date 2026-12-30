import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct ShortcutsSettingsModelTests {
    @Test func recordingCaptureEscAndClearUpdateUIStoreAndRegistration() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        var fired: [HotKeyAction] = []
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { fired.append($0) }
        )
        let original = HotKeyBinding.activatePutDefault
        model.beginRecording(for: .activatePut)
        #expect(model.recordingAction == .activatePut)
        #expect(model.rows.first?.isRecording == true)
        #expect(model.rows.first?.value == ShortcutsPresentation.recordingPrompt)

        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        let expected = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        #expect(model.recordingAction == nil)
        #expect(model.hotKeyMessage == nil)
        #expect(model.bindings[.activatePut] == expected)
        #expect(model.displayValue(for: .activatePut) == "⌥⌘N")
        #expect(try store.hotKeyBinding(for: .activatePut) == expected)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == expected)
        #expect(!registrar.activeBindings.values.contains(original))
        registrar.fire(id: GlobalHotKeyID.activatePut)
        #expect(fired == [.activatePut])

        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(keyCode: UInt16(kVK_Escape), modifierFlags: [])
        #expect(model.recordingAction == nil)
        #expect(model.bindings[.activatePut] == expected)
        #expect(model.displayValue(for: .activatePut) == "⌥⌘N")
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == expected)

        model.clearBinding(for: .activatePut)
        #expect(model.bindings[.activatePut] == nil)
        #expect(model.displayValue(for: .activatePut) == ShortcutsPresentation.unboundValue)
        #expect(try store.hotKeyBinding(for: .activatePut) == nil)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == nil)
        #expect(registrar.unregisteredIDs.contains(GlobalHotKeyID.activatePut))
        #expect(fired == [.activatePut])

        let relaunchedRegistrar = FakeShortcutRegistrar()
        let relaunched = ShortcutsSettingsModel(
            store: store,
            registrar: relaunchedRegistrar,
            onHotKeyAction: { _ in }
        )
        #expect(relaunched.bindings[.activatePut] == nil)
        #expect(relaunchedRegistrar.activeBindings[GlobalHotKeyID.activatePut] == nil)
        #expect(
            relaunchedRegistrar.activeBindings[GlobalHotKeyID.showNextRegisterBin]
                == .showNextRegisterBinDefault
        )
    }

    @Test func duplicateAndMissingModifierRejectionsRestorePreviousBinding() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_RightBracket),
            modifierFlags: [.command]
        )
        #expect(model.recordingAction == nil)
        #expect(model.bindings[.activatePut] == .activatePutDefault)
        #expect(model.rows.first?.value == "⇧⌘V")
        #expect(
            model.hotKeyMessage
                == ShortcutsPresentation.duplicateMessage(for: .showNextRegisterBin)
        )
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == .activatePutDefault)
        #expect(try store.hotKeyBinding(for: .activatePut) == .activatePutDefault)

        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(keyCode: UInt16(kVK_ANSI_N), modifierFlags: [])
        #expect(model.recordingAction == nil)
        #expect(model.hotKeyMessage == ShortcutsPresentation.missingModifierMessage)
        #expect(model.bindings[.activatePut] == .activatePutDefault)
        #expect(model.rows.first?.value == "⇧⌘V")
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == .activatePutDefault)
    }

    @Test func restoreDefaultsRebindsClearedAndChangedShortcuts() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )

        #expect(!model.canRestoreDefaultBindings)

        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.clearBinding(for: .showNextRegisterBin)
        #expect(model.canRestoreDefaultBindings)

        model.restoreDefaultBindings()

        #expect(!model.canRestoreDefaultBindings)
        #expect(model.hotKeyMessage == nil)
        for action in HotKeyAction.allCases {
            #expect(model.bindings[action] == action.defaultBinding)
            #expect(try store.hotKeyBinding(for: action) == action.defaultBinding)
            #expect(registrar.activeBindings[action.globalHotKeyID] == action.defaultBinding)
        }
    }

    @Test func restoreDefaultBindingRestoresOnlySelectedRow() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        let originalNext = HotKeyBinding.showNextRegisterBinDefault

        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.clearBinding(for: .showNextRegisterBin)
        #expect(model.rows.first { $0.action == .activatePut }?.canRestoreDefault == true)
        #expect(model.rows.first { $0.action == .showNextRegisterBin }?.canRestoreDefault == true)
        #expect(model.rows.first { $0.action == .showPreviousRegisterBin }?.canRestoreDefault == false)

        model.restoreDefaultBinding(for: .showNextRegisterBin)

        #expect(model.bindings[.showNextRegisterBin] == originalNext)
        #expect(registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == originalNext)
        #expect(try store.hotKeyBinding(for: .showNextRegisterBin) == originalNext)
        #expect(model.rows.first { $0.action == .showNextRegisterBin }?.canRestoreDefault == false)
        #expect(model.rows.first { $0.action == .activatePut }?.canRestoreDefault == true)
        #expect(model.bindings[.activatePut] != .activatePutDefault)

        model.restoreDefaultBinding(for: .activatePut)
        #expect(model.bindings[.activatePut] == .activatePutDefault)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == .activatePutDefault)
        #expect(try store.hotKeyBinding(for: .activatePut) == .activatePutDefault)
        #expect(!model.canRestoreDefaultBindings)
    }

    @Test func restoreDefaultsUndoesSwappedShortcuts() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )

        // Swap: move next off its default, activate takes it, then next takes
        // activate's default.
        model.beginRecording(for: .showNextRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_RightBracket),
            modifierFlags: [.command]
        )
        model.beginRecording(for: .showNextRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_V),
            modifierFlags: [.command, .shift]
        )
        #expect(model.bindings[.activatePut] == .showNextRegisterBinDefault)
        #expect(model.bindings[.showNextRegisterBin] == .activatePutDefault)

        model.restoreDefaultBindings()

        #expect(!model.canRestoreDefaultBindings)
        #expect(model.hotKeyMessage == nil)
        for action in HotKeyAction.allCases {
            #expect(model.bindings[action] == action.defaultBinding)
            #expect(try store.hotKeyBinding(for: action) == action.defaultBinding)
            #expect(registrar.activeBindings[action.globalHotKeyID] == action.defaultBinding)
        }
    }

    @Test func restoreDefaultBindingReleasesAnotherRowsHold() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        model.beginRecording(for: .showNextRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_RightBracket),
            modifierFlags: [.command]
        )
        model.beginRecording(for: .showNextRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_V),
            modifierFlags: [.command, .shift]
        )
        #expect(model.bindings[.showNextRegisterBin] == .activatePutDefault)

        model.restoreDefaultBinding(for: .activatePut)

        #expect(model.hotKeyMessage == nil)
        #expect(model.bindings[.activatePut] == .activatePutDefault)
        #expect(model.bindings[.showNextRegisterBin] == nil)
        #expect(try store.hotKeyBinding(for: .activatePut) == .activatePutDefault)
        #expect(try store.hotKeyBinding(for: .showNextRegisterBin) == nil)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == .activatePutDefault)
        #expect(registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == nil)
        #expect(model.rows.first { $0.action == .showNextRegisterBin }?.canRestoreDefault == true)
    }

    @Test func restoreDefaultsReleasesBlockingDefaultHeldByAnotherRow() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        let changed = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.beginRecording(for: .showPreviousRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_V),
            modifierFlags: [.command, .shift]
        )
        #expect(model.bindings[.activatePut] == changed)
        #expect(model.bindings[.showPreviousRegisterBin] == .activatePutDefault)

        model.restoreDefaultBindings()

        #expect(!model.canRestoreDefaultBindings)
        #expect(model.hotKeyMessage == nil)
        for action in HotKeyAction.allCases {
            #expect(model.bindings[action] == action.defaultBinding)
            #expect(try store.hotKeyBinding(for: action) == action.defaultBinding)
            #expect(registrar.activeBindings[action.globalHotKeyID] == action.defaultBinding)
        }
    }

    @Test func restoreDefaultBindingFailureKeepsPreviousBinding() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        let changed = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        registrar.failingBindings.insert(.activatePutDefault)

        model.restoreDefaultBinding(for: .activatePut)

        #expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
        #expect(model.bindings[.activatePut] == changed)
        #expect(model.rows.first { $0.action == .activatePut }?.canRestoreDefault == true)
        #expect(try store.hotKeyBinding(for: .activatePut) == changed)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == changed)
    }

    @Test func restoreDefaultBindingsFailureRollsBackEarlierChanges() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        let changedActivate = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        let changedNext = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_M),
            modifiers: UInt32(cmdKey | optionKey)
        )
        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        model.beginRecording(for: .showNextRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_M),
            modifierFlags: [.command, .option]
        )
        registrar.failingBindings.insert(.showNextRegisterBinDefault)

        model.restoreDefaultBindings()

        #expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
        #expect(model.bindings[.activatePut] == changedActivate)
        #expect(model.bindings[.showNextRegisterBin] == changedNext)
        #expect(model.canRestoreDefaultBindings)
        #expect(try store.hotKeyBinding(for: .activatePut) == changedActivate)
        #expect(try store.hotKeyBinding(for: .showNextRegisterBin) == changedNext)
        #expect(registrar.activeBindings[GlobalHotKeyID.activatePut] == changedActivate)
        #expect(registrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == changedNext)
    }

    @Test func systemRejectedBindingKeepsPreviousActiveAndPersisted() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let rejected = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_K),
            modifiers: UInt32(cmdKey | optionKey)
        )
        registrar.failingBindings.insert(rejected)
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )
        model.beginRecording(for: .showPreviousRegisterBin)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_K),
            modifierFlags: [.command, .option]
        )
        #expect(model.recordingAction == nil)
        #expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
        #expect(model.bindings[.showPreviousRegisterBin] == .showPreviousRegisterBinDefault)
        #expect(
            model.displayValue(for: .showPreviousRegisterBin)
                == HotKeyBinding.showPreviousRegisterBinDefault.displayString
        )
        #expect(
            registrar.activeBindings[GlobalHotKeyID.showPreviousRegisterBin]
                == .showPreviousRegisterBinDefault
        )
        #expect(
            try store.hotKeyBinding(for: .showPreviousRegisterBin)
                == .showPreviousRegisterBinDefault
        )
    }
}
