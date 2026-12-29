import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

@MainActor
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
            relaunchedRegistrar.activeBindings[GlobalHotKeyID.showNextPutboard]
                == .showNextPutboardDefault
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
                == ShortcutsPresentation.duplicateMessage(for: .showNextPutboard)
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
        model.beginRecording(for: .showPreviousPutboard)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_K),
            modifierFlags: [.command, .option]
        )
        #expect(model.recordingAction == nil)
        #expect(model.hotKeyMessage == ShortcutsPresentation.unavailableMessage)
        #expect(model.bindings[.showPreviousPutboard] == .showPreviousPutboardDefault)
        #expect(
            model.displayValue(for: .showPreviousPutboard)
                == HotKeyBinding.showPreviousPutboardDefault.displayString
        )
        #expect(
            registrar.activeBindings[GlobalHotKeyID.showPreviousPutboard]
                == .showPreviousPutboardDefault
        )
        #expect(
            try store.hotKeyBinding(for: .showPreviousPutboard)
                == .showPreviousPutboardDefault
        )
    }
}
