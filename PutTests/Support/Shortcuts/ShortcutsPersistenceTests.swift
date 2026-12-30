import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct ShortcutsPersistenceTests {

    @Test func modifierPickersRejectConflictsAndPersistValidSelections() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        var quickChanges: [PlainTextModifier] = []
        var plainChanges: [PlainTextModifier] = []
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in },
            onQuickPasteModifierChange: { quickChanges.append($0) },
            onPlainTextModifierChange: { plainChanges.append($0) }
        )

        model.setQuickPasteModifier(.shift)
        #expect(model.quickPasteModifier == .command)
        #expect(model.modifierMessage == ShortcutsPresentation.modifierConflictMessage)
        #expect(try store.quickPasteModifier() == .command)
        #expect(quickChanges.isEmpty)

        model.setPlainTextModifier(.command)
        #expect(model.plainTextModifier == .shift)
        #expect(model.modifierMessage == ShortcutsPresentation.modifierConflictMessage)
        #expect(try store.plainTextModifier() == .shift)
        #expect(plainChanges.isEmpty)

        model.setQuickPasteModifier(.option)
        #expect(model.quickPasteModifier == .option)
        #expect(model.modifierMessage == nil)
        #expect(try store.quickPasteModifier() == .option)
        #expect(quickChanges == [.option])

        model.setPlainTextModifier(.control)
        #expect(model.plainTextModifier == .control)
        #expect(model.modifierMessage == nil)
        #expect(try store.plainTextModifier() == .control)
        #expect(plainChanges == [.control])

        model.setPlainTextModifier(.option)
        #expect(model.plainTextModifier == .control)
        #expect(model.modifierMessage == ShortcutsPresentation.modifierConflictMessage)
        #expect(try store.plainTextModifier() == .control)
        #expect(plainChanges == [.control])
    }

    @Test func allShortcutSettingsPersistDeviceLocallyAndStayOutOfProjection() throws {
        let store = try ShortcutFixtures.makeStore()
        let baseline = try store.projectionSnapshot()
        let firstRegistrar = FakeShortcutRegistrar()
        let first = ShortcutsSettingsModel(
            store: store,
            registrar: firstRegistrar,
            onHotKeyAction: { _ in }
        )
        let custom = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_P),
            modifiers: UInt32(cmdKey | optionKey)
        )
        first.beginRecording(for: .activatePut)
        first.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_P),
            modifierFlags: [.command, .option]
        )
        first.clearBinding(for: .showNextRegisterBin)
        first.setQuickPasteModifier(.option)
        first.setPlainTextModifier(.control)
        #expect(firstRegistrar.activeBindings[GlobalHotKeyID.activatePut] == custom)
        #expect(firstRegistrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == nil)
        #expect(try store.projectionSnapshot() == baseline)

        let relaunchedRegistrar = FakeShortcutRegistrar()
        let relaunched = ShortcutsSettingsModel(
            store: store,
            registrar: relaunchedRegistrar,
            onHotKeyAction: { _ in }
        )
        #expect(relaunched.bindings[.activatePut] == custom)
        #expect(relaunched.bindings[.showNextRegisterBin] == nil)
        #expect(relaunched.bindings[.showPreviousRegisterBin] == .showPreviousRegisterBinDefault)
        #expect(relaunchedRegistrar.activeBindings[GlobalHotKeyID.activatePut] == custom)
        #expect(relaunchedRegistrar.activeBindings[GlobalHotKeyID.showNextRegisterBin] == nil)
        #expect(
            relaunchedRegistrar.activeBindings[GlobalHotKeyID.showPreviousRegisterBin]
                == .showPreviousRegisterBinDefault
        )
        #expect(relaunched.quickPasteModifier == .option)
        #expect(relaunched.plainTextModifier == .control)
        #expect(Set(relaunchedRegistrar.activeBindings.keys) == [1, 3])
        #expect(try store.projectionSnapshot() == baseline)
    }
}
