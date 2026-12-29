import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

@MainActor
struct ShortcutValidationTests {
    @Test func defaultsRowsAndModifierOptionsMatchShortcutsSpec() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in }
        )

        #expect(model.rows.map(\.action) == HotKeyAction.allCases)
        #expect(
            model.rows.map(\.title) == [
                "Activate Put", "Show next Putboard", "Show previous Putboard",
            ]
        )
        #expect(model.rows.map(\.value) == ["⇧⌘V", "⌘]", "⌘["])
        #expect(model.rows.allSatisfy { $0.isBound && !$0.isRecording })
        #expect(model.quickPasteModifier == .command)
        #expect(model.plainTextModifier == .shift)
        #expect(ShortcutsPresentation.quickPasteDigits == "1…9")
        #expect(
            model.modifierOptions.map(\.pickerLabel) == [
                "⌘ Command", "⇧ Shift", "⌥ Option", "⌃ Control",
            ]
        )
        #expect(Set(model.modifierOptions.map(\.displayGlyph)) == ["⌘", "⇧", "⌥", "⌃"])

        #expect(
            registrar.activeBindings == [
                GlobalHotKeyID.activatePut: .activatePutDefault,
                GlobalHotKeyID.showNextPutboard: .showNextPutboardDefault,
                GlobalHotKeyID.showPreviousPutboard: .showPreviousPutboardDefault,
            ]
        )
        #expect(
            Set(SettingsTab.allCases.map(\.title))
                == ["General", "Shortcuts", "Rules", "Sync"]
        )
        #expect(SettingsTab.shortcuts.helpText.contains("Record global shortcuts"))
        #expect(!SettingsTab.shortcuts.helpText.contains("coming soon"))
    }

    @Test func recordingStateTransitionsArePure() {
        var state = ShortcutRecordingState()
        #expect(!state.isRecording)
        #expect(state.recordingAction == nil)

        state.begin(for: .activatePut)
        #expect(state.isRecording)
        #expect(state.recordingAction == .activatePut)
        #expect(state.finish() == .activatePut)
        #expect(!state.isRecording)

        state.begin(for: .showPreviousPutboard)
        state.cancel()
        #expect(state.recordingAction == nil)
        #expect(state.finish() == nil)
    }

    @Test func validationRequiresModifierAndDetectsDuplicates() throws {
        let candidate = try ShortcutValidation.candidate(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option, .capsLock]
        ).get()
        let expected = HotKeyBinding(
            keyCode: UInt32(kVK_ANSI_N),
            modifiers: UInt32(cmdKey | optionKey)
        )
        #expect(candidate == expected)
        #expect(candidate.displayString == "⌥⌘N")

        let missing = ShortcutValidation.candidate(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.capsLock]
        )
        if case .failure(let rejection) = missing {
            #expect(rejection == .missingModifier)
            #expect(rejection.message == ShortcutsPresentation.missingModifierMessage)
        } else {
            Issue.record("Expected missing-modifier rejection")
        }

        let bindings: [HotKeyAction: HotKeyBinding] = [
            .activatePut: .activatePutDefault,
            .showNextPutboard: .showNextPutboardDefault,
        ]
        #expect(
            ShortcutValidation.duplicate(
                of: .showNextPutboardDefault,
                for: .activatePut,
                in: bindings
            ) == .showNextPutboard
        )
        #expect(
            ShortcutValidation.duplicate(
                of: .activatePutDefault,
                for: .activatePut,
                in: bindings
            ) == nil
        )
        #expect(
            ShortcutValidation.duplicate(
                of: HotKeyBinding(
                    keyCode: UInt32(kVK_ANSI_N),
                    modifiers: UInt32(cmdKey | optionKey)
                ),
                for: .activatePut,
                in: bindings
            ) == nil
        )
    }

    @Test func carbonModifierMaskSharesShortcutValidationMapping() {
        let cases: [(NSEvent.ModifierFlags, UInt32)] = [
            ([], 0),
            (.control, UInt32(controlKey)),
            (.option, UInt32(optionKey)),
            (.shift, UInt32(shiftKey)),
            (.command, UInt32(cmdKey)),
            (
                [.command, .option, .control, .shift],
                UInt32(cmdKey | optionKey | controlKey | shiftKey)
            ),
        ]
        for (flags, expected) in cases {
            #expect(ShortcutValidation.carbonModifiers(for: flags) == expected)
        }
        for modifier in PlainTextModifier.pickerOptions {
            #expect(
                modifier.carbonModifierMask
                    == ShortcutValidation.carbonModifiers(for: modifier.flags))
        }
    }
}
