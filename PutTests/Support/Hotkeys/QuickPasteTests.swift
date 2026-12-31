import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

final class FakeHotKeyRegistrar: HotKeyRegistering {
    struct Registration: Equatable {
        var id: UInt32
        var binding: HotKeyBinding
    }

    private(set) var registrations: [Registration] = []
    private(set) var actions: [UInt32: () -> Void] = [:]
    private(set) var unregisteredIDs: [UInt32] = []
    var succeeds = true

    func register(
        binding: HotKeyBinding,
        id: UInt32,
        action: @escaping () -> Void
    ) -> Bool {
        guard succeeds else { return false }
        registrations.append(Registration(id: id, binding: binding))
        actions[id] = action
        return true
    }

    func unregister(id: UInt32) {
        unregisteredIDs.append(id)
        actions[id] = nil
    }

    func fire(id: UInt32) {
        actions[id]?()
    }
}

struct QuickPasteTests {
    private let base = CaptureTestSupport.baseTime
    private let historyID = RegisterBinIdentifiers.clipboardHistory

    private func makeStore() throws -> SwiftDataPutStore {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
        return store
    }

    private func makeOverlay(store: SwiftDataPutStore) -> OverlayStore {
        OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
    }

    private func textRegister(_ text: String, at time: TimeInterval) -> RegisterSnapshot {
        let date = base.addingTimeInterval(time)
        return RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
    }

    private func makeController(
        store: OverlayStore,
        flags: @escaping () -> NSEvent.ModifierFlags,
        pasteboard: FakePasteboard,
        registrar: (any HotKeyRegistering)? = nil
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

    @Test func quickPasteRegistrationLifecycleFollowsOpenStateAndModifier() {
        let registrar = FakeHotKeyRegistrar()
        var firedSlots: [Int] = []
        let manager = QuickPasteHotKeyManager(registrar: registrar) {
            firedSlots.append($0)
        }

        manager.modifierDidChange(to: .shift, isOpen: false)
        #expect(registrar.registrations.isEmpty)
        #expect(registrar.unregisteredIDs.isEmpty)

        manager.overlayDidOpen(modifier: .command)
        #expect(registrar.registrations.count == 9)
        let commandIDs = registrar.registrations.map(\.id)
        #expect(Set(commandIDs).count == 9)
        #expect(commandIDs.allSatisfy { ![1, 2, 3].contains($0) })
        let expectedKeys: [UInt32] = [
            UInt32(kVK_ANSI_1), UInt32(kVK_ANSI_2), UInt32(kVK_ANSI_3),
            UInt32(kVK_ANSI_4), UInt32(kVK_ANSI_5), UInt32(kVK_ANSI_6),
            UInt32(kVK_ANSI_7), UInt32(kVK_ANSI_8), UInt32(kVK_ANSI_9),
        ]
        #expect(registrar.registrations.map(\.binding.keyCode) == expectedKeys)
        #expect(
            registrar.registrations.allSatisfy {
                $0.binding.modifiers == UInt32(cmdKey)
            }
        )
        registrar.fire(id: GlobalHotKeyID.quickPaste(slot: 5))
        #expect(firedSlots == [5])

        manager.update(isOpen: true, modifier: .command)
        #expect(registrar.registrations.count == 9)

        manager.modifierDidChange(to: .shift, isOpen: true)
        #expect(registrar.unregisteredIDs.count == 9)
        #expect(registrar.registrations.count == 18)
        let shiftRegistrations = Array(registrar.registrations.suffix(9))
        #expect(Set(shiftRegistrations.map(\.id)) == Set(commandIDs))
        #expect(
            shiftRegistrations.allSatisfy {
                $0.binding.modifiers == UInt32(shiftKey)
            }
        )

        manager.overlayDidClose()
        #expect(registrar.unregisteredIDs.count == 18)
        manager.modifierDidChange(to: .option, isOpen: false)
        #expect(registrar.registrations.count == 18)
        #expect(registrar.unregisteredIDs.count == 18)
    }

    @Test func controllerModifierChangeWhileClosedDoesNotRegister() {
        let registrar = FakeHotKeyRegistrar()
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        let controller = makeController(
            store: overlay,
            flags: { [] },
            pasteboard: FakePasteboard(),
            registrar: registrar
        )
        controller.quickPasteModifier = .option
        #expect(registrar.registrations.isEmpty)
        #expect(registrar.unregisteredIDs.isEmpty)
        #expect(overlay.quickPasteModifier == .option)
    }

    @Test func quickPasteSlotsRenumberOverFilteredListAndOutOfRangeNoOps() async throws {
        let newest = textRegister("Alpha One", at: 10)
        let beta = textRegister("Beta", at: 9)
        let oldest = textRegister("Alphabet", at: 8)
        let loader = LocalRegisterLoader(registers: [newest, beta, oldest])

        var committed: [UUID] = []
        let overlay = OverlayStore(loader: loader) { committed.append($0.id) }
        await overlay.presentForTesting()
        await overlay.updateSearchForTesting("alpha")

        #expect(overlay.visibleRegisters.map(\.id) == [newest.id, oldest.id])
        #expect(overlay.visibleRegister(atQuickPasteSlot: 1)?.id == newest.id)
        #expect(overlay.visibleRegister(atQuickPasteSlot: 2)?.id == oldest.id)
        #expect(overlay.visibleRegister(atQuickPasteSlot: 3) == nil)
        #expect(overlay.visibleRegister(atQuickPasteSlot: 0) == nil)
        #expect(overlay.visibleRegister(atQuickPasteSlot: 10) == nil)

        #expect(await overlay.quickPasteLazily(slot: 2)?.id == oldest.id)
        #expect(committed == [oldest.id])
        #expect(await overlay.quickPasteLazily(slot: 3) == nil)
        #expect(await overlay.quickPasteLazily(slot: 0) == nil)
        #expect(await overlay.quickPasteLazily(slot: 10) == nil)
        #expect(committed == [oldest.id])

        await overlay.updateSearchForTesting("missing")
        #expect(await overlay.quickPasteLazily(slot: 1) == nil)
        #expect(committed == [oldest.id])
    }

    @Test func quickPasteCommitsVisibleRichCardWithPlainTextModifier() async throws {
        let store = try makeStore()
        let richSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: Data("rtf".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("Hello rich".utf8)
                ),
            ])
        ])
        let rich = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .richText,
            text: "Hello rich",
            snapshotPayload: try JSONEncoder().encode(richSnapshot),
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        try store.saveRegister(rich)

        var flags: NSEvent.ModifierFlags = [.command]
        let pasteboard = FakePasteboard()
        let overlay = makeOverlay(store: store)
        let controller = makeController(
            store: overlay,
            flags: { flags },
            pasteboard: pasteboard
        )
        overlay.onCommit = { controller.commit($0) }
        await overlay.presentForTesting()
        await overlay.updateSearchForTesting("hello")
        controller.handleQuickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(pasteboard.writtenSnapshots.last == richSnapshot)

        await overlay.presentForTesting()
        await overlay.updateSearchForTesting("hello")
        flags = [.command, .shift]
        controller.handleQuickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello rich"))

        await overlay.presentForTesting()
        await overlay.updateSearchForTesting("hello")
        #expect(!overlay.alwaysPastePlainText)
        overlay.alwaysPastePlainText = true
        flags = [.command]
        controller.handleQuickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        await controller.waitForPendingCommit()
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello rich"))
    }

    @Test func quickPasteBlocksMissingReferences() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let file = try FileTestFixtures.writeFile("doc.txt", in: root)
        let harness = try FileCaptureHarness(storageMode: .reference)
        let registerID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [file])
            ))?.registerID
        )
        try FileManager.default.removeItem(at: file)

        var committed: [UUID] = []
        let overlay = OverlayStore(
            store: harness.store,
            fileReferences: harness.fileReferences,
            loader: SwiftDataRegisterLoader(
                container: (harness.store as! SwiftDataPutStore).container,
                fileReferences: harness.fileReferences
            )
        )
        overlay.onCommit = { committed.append($0.id) }
        await overlay.presentForTesting()
        #expect(await overlay.quickPasteLazily(slot: 1) == nil)
        overlay.quickPaste(slot: 1)
        await overlay.waitForPendingRegisterAction()
        #expect(committed.isEmpty)
        #expect(overlay.registers.first?.id == registerID)
    }

    @Test func quickPasteBadgesAndPlainTextGlyphFollowHeldModifiers() async throws {
        let registers = (0..<10).map { index in
            textRegister("Register \(index)", at: TimeInterval(index))
        }
        let overlay = OverlayStore(loader: LocalRegisterLoader(registers: registers))
        await overlay.presentForTesting()

        #expect(overlay.quickPasteModifier == .command)
        #expect(overlay.quickPasteBadge(for: 1) == nil)
        #expect(overlay.activePlainTextGlyph == nil)

        overlay.updateModifierFlags([.command])
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(!overlay.isPlainTextModifierHeld)
        #expect(overlay.quickPasteBadge(for: 1) == "⌘1")
        #expect(overlay.quickPasteBadge(for: 9) == "⌘9")
        #expect(overlay.quickPasteBadge(for: 10) == nil)
        #expect(overlay.quickPasteBadge(for: 0) == nil)
        #expect(overlay.activePlainTextGlyph == nil)

        overlay.updateModifierFlags([.command, .shift])
        #expect(overlay.isQuickPasteModifierHeld)
        #expect(overlay.isPlainTextModifierHeld)
        #expect(overlay.activePlainTextGlyph == "character.text.justify")
        #expect(overlay.quickPasteBadge(for: 2) == "⌘2")

        overlay.alwaysPastePlainText = true
        #expect(overlay.activePlainTextGlyph == nil)
        overlay.alwaysPastePlainText = false
        #expect(overlay.activePlainTextGlyph == "character.text.justify")

        overlay.quickPasteModifier = .option
        overlay.updateModifierFlags([.option, .shift])
        #expect(overlay.quickPasteBadge(for: 3) == "⌥3")
        #expect(overlay.activePlainTextGlyph == "character.text.justify")
        #expect(overlay.selectedRegisterID == overlay.visibleRegisters.first?.id)

        overlay.updateModifierFlags([])
        #expect(overlay.quickPasteBadge(for: 1) == nil)
        #expect(overlay.activePlainTextGlyph == nil)
        #expect(overlay.visibleRegisters.count == 10)
        #expect(overlay.selectedRegisterID == overlay.visibleRegisters.first?.id)
    }

    @Test func cardMetadataShowsQuickBadgePlainGlyphAndIntactCounts() throws {
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: historyID,
            kind: .text,
            text: "Café",
            sourceAppName: "Notes",
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
        let metadata = RegisterCardMetadata.make(
            for: register,
            quickPasteBadge: "⌘1",
            plainTextModifierGlyph: "character.text.justify"
        )
        #expect(metadata.footerText == "4 characters")
        #expect(metadata.quickPasteBadge == "⌘1")
        #expect(metadata.plainTextModifierGlyph == nil)
        #expect(metadata.accessibilityLabel == "Text, 4 characters, Notes")

        let plain = RegisterCardMetadata.make(for: register)
        #expect(plain.quickPasteBadge == nil)
        #expect(plain.plainTextModifierGlyph == nil)
        #expect(plain.footerText == "4 characters")
    }
}
