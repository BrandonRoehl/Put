import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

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
                "Activate Put", "Show next Bin", "Show previous Bin",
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
                GlobalHotKeyID.showNextRegisterBin: .showNextRegisterBinDefault,
                GlobalHotKeyID.showPreviousRegisterBin: .showPreviousRegisterBinDefault,
            ]
        )
        #expect(
            Set(SettingsTab.allCases.map(\.title))
                == ["General", "Shortcuts", "Rules", "Sync", "MCP", "Updates"]
        )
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

        state.begin(for: .showPreviousRegisterBin)
        state.cancel()
        #expect(state.recordingAction == nil)
        #expect(state.finish() == nil)
    }

    @Test func recordingStateAcceptsKeysOnlyWhileFocusedAndRecording() {
        var state = ShortcutRecordingState()
        state.begin(for: .activatePut)
        #expect(state.acceptsKey(isFieldFocused: true))
        #expect(!state.acceptsKey(isFieldFocused: false))
        state.cancel()
        #expect(!state.acceptsKey(isFieldFocused: true))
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
            .showNextRegisterBin: .showNextRegisterBinDefault,
        ]
        #expect(
            ShortcutValidation.duplicate(
                of: .showNextRegisterBinDefault,
                for: .activatePut,
                in: bindings
            ) == .showNextRegisterBin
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

    @Test func recordingFocusDecisionsDoNotCancelBeforeFocusArrives() {
        var state = ShortcutRecordingState()

        // Recording starts; SwiftUI has not applied focus to the row yet.
        state.begin(for: .activatePut)
        #expect(
            state.decision(for: .recordingActionChanged, focusedRow: nil) == .none
        )
        #expect(state.recordingAction == .activatePut)

        // Focus arrives on the recording row.
        #expect(
            state.decision(for: .recordingFocusChanged, focusedRow: .activatePut)
                == .startMonitoring
        )

        // Focus leaves the recording row.
        #expect(
            state.decision(for: .recordingFocusChanged, focusedRow: nil)
                == .cancelRecording
        )

        // Recording row clears; focus is cleared and monitoring stops.
        state.cancel()
        #expect(
            state.decision(for: .recordingActionChanged, focusedRow: nil)
                == .clearFocus
        )
        #expect(
            state.decision(for: .recordingFocusChanged, focusedRow: nil)
                == .stopMonitoring
        )
    }
}
