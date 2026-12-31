import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

struct ShortcutsIntegrationTests {
    @Test func quickPasteModifierSettingsFollowClosedAndOpenLifecycle() throws {
        let store = try ShortcutFixtures.makeStore()
        let registrar = FakeShortcutRegistrar()
        var isOpen = false
        let manager = QuickPasteHotKeyManager(registrar: registrar) { _ in }
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in },
            onQuickPasteModifierChange: { modifier in
                manager.modifierDidChange(to: modifier, isOpen: isOpen)
            }
        )

        #expect(model.quickPasteModifier == .command)
        #expect(registrar.quickPasteIDs.isEmpty)
        #expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

        model.setQuickPasteModifier(.option)
        #expect(try store.quickPasteModifier() == .option)
        #expect(registrar.quickPasteIDs.isEmpty)
        #expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

        isOpen = true
        manager.overlayDidOpen(modifier: model.quickPasteModifier)
        #expect(registrar.quickPasteIDs == Array(100...108))
        for id in UInt32(100)...UInt32(108) {
            #expect(registrar.activeBindings[id]?.modifiers == UInt32(optionKey))
        }

        model.setQuickPasteModifier(.control)
        #expect(try store.quickPasteModifier() == .control)
        #expect(registrar.quickPasteIDs == Array(100...108))
        for id in UInt32(100)...UInt32(108) {
            #expect(registrar.activeBindings[id]?.modifiers == UInt32(controlKey))
        }
        #expect(
            Set(registrar.unregisteredIDs).isSuperset(of: Set(Array(UInt32(100)...UInt32(108))))
        )

        manager.overlayDidClose()
        isOpen = false
        #expect(registrar.quickPasteIDs.isEmpty)
        let historyCount = registrar.registerCalls.count
        model.setQuickPasteModifier(.command)
        #expect(try store.quickPasteModifier() == .command)
        #expect(registrar.quickPasteIDs.isEmpty)
        #expect(registrar.registerCalls.count == historyCount)
    }

    @Test func plainTextModePersistsUpdatesOverlayLiveAndCombinesWithQuickPaste() async throws {
        let store = try ShortcutFixtures.makeStore()
        let (register, snapshot) = try ShortcutFixtures.richRegister()
        try store.saveRegister(register)
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        let pasteboard = FakePasteboard()
        let registrar = FakeShortcutRegistrar()
        var flags: NSEvent.ModifierFlags = [.command, .option]
        let controller = ShortcutFixtures.makeController(
            store: overlay,
            registrar: registrar,
            pasteboard: pasteboard,
            flags: { flags }
        )
        overlay.onCommit = { controller.commit($0) }
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { _ in },
            onQuickPasteModifierChange: { controller.quickPasteModifier = $0 },
            onPlainTextModifierChange: { controller.plainTextModifier = $0 }
        )
        await overlay.presentForTesting()
        #expect(Set(registrar.activeBindings.keys) == [1, 2, 3])

        model.setPlainTextModifier(.option)
        #expect(try store.plainTextModifier() == .option)
        #expect(controller.plainTextModifier == .option)
        #expect(overlay.plainTextModifier == .option)
        #expect(Set(registrar.activeBindings.keys) == [1, 2, 3])
        #expect(overlay.isPlainTextModifierHeld)
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.activePlainTextGlyph == "character.text.justify")
        #expect(overlay.quickPasteBadge(for: 1) == "⌘1")

        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))
        await overlay.presentForTesting()
        controller.handleQuickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

        model.setPlainTextModifier(.control)
        #expect(overlay.plainTextModifier == .control)
        #expect(!overlay.isPlainTextModifierHeld)
        #expect(overlay.activePlainTextGlyph == nil)
        #expect(overlay.quickPasteBadge(for: 1) == "⌘1")
        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == snapshot)

        model.setQuickPasteModifier(.option)
        #expect(controller.quickPasteModifier == .option)
        flags = [.control, .option]
        await overlay.presentForTesting()
        overlay.updateModifierFlags(flags)
        #expect(overlay.activePlainTextGlyph == "character.text.justify")
        #expect(overlay.quickPasteBadge(for: 1) == "⌥1")
        controller.handleQuickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))
    }

    @Test func controllerTogglesAndCyclesWithReboundBindingsViaFakeRegistrar() async throws {
        let store = try ShortcutFixtures.makeStore()
        _ = try store.createRegisterBin(name: "One", color: .blue, at: ShortcutFixtures.base)
        _ = try store.createRegisterBin(
            name: "Two",
            color: .green,
            at: ShortcutFixtures.base.addingTimeInterval(1)
        )
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        let registrar = FakeShortcutRegistrar()
        let controller = ShortcutFixtures.makeController(
            store: overlay,
            registrar: registrar,
            pasteboard: FakePasteboard()
        )
        defer {
            if controller.isOpen {
                controller.dismiss()
            }
        }
        let model = ShortcutsSettingsModel(
            store: store,
            registrar: registrar,
            onHotKeyAction: { action in
                switch action {
                case .activatePut:
                    controller.toggle()
                case .showNextRegisterBin:
                    controller.showNextRegisterBin()
                case .showPreviousRegisterBin:
                    controller.showPreviousRegisterBin()
                }
            }
        )

        registrar.fire(id: GlobalHotKeyID.activatePut)
        await overlay.waitForPendingSummaryLoad()
        #expect(controller.isOpen)
        registrar.fire(id: GlobalHotKeyID.activatePut)
        #expect(!controller.isOpen)

        model.beginRecording(for: .activatePut)
        model.handleRecordedKey(
            keyCode: UInt16(kVK_ANSI_N),
            modifierFlags: [.command, .option]
        )
        registrar.fire(id: GlobalHotKeyID.activatePut)
        await overlay.waitForPendingSummaryLoad()
        #expect(controller.isOpen)

        let boardIDs = overlay.registerBins.map(\.id)
        #expect(boardIDs.count == 3)
        // Other tests can change the process-wide key window during each await.
        controller.panel?.makeKey()
        registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.activeRegisterBinID == boardIDs[1])
        controller.panel?.makeKey()
        registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.activeRegisterBinID == boardIDs[2])
        controller.panel?.makeKey()
        registrar.fire(id: GlobalHotKeyID.showPreviousRegisterBin)
        await overlay.waitForPendingSummaryLoad()
        #expect(overlay.activeRegisterBinID == boardIDs[1])

        registrar.fire(id: GlobalHotKeyID.activatePut)
        #expect(!controller.isOpen)
        registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
        await overlay.waitForPendingSummaryLoad()
        #expect(controller.isOpen)
        #expect(overlay.activeRegisterBinID == boardIDs[2])
    }
}
