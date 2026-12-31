import AppKit
import Foundation
import Testing

@testable import Put

struct GeneralSettingsModelTests {
    @Test func defaultsPersistDeviceLocallyAndOnlyHistoryCapacityProjects() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: GeneralSettingsFixtures.base))
        let launch = FakeLaunchAtLoginService(isEnabled: false)
        let model = GeneralSettingsFixtures.makeModel(store: store, launch: launch)

        #expect(model.launchAtLoginEnabled)
        #expect(launch.setCalls == [true])
        #expect(!model.alwaysPastePlainText)
        #expect(model.fileStorageMode == .reference)
        #expect(!model.pasteImagesAsFiles)
        #expect(!model.soundEffectsEnabled)
        #expect(model.showMenuBarIcon)
        #expect(model.showPutDuringScreenSharing)
        #expect(model.historyCapacity == 1_000)
        #expect(model.historyCapacityIndex == 1)
        #expect(try store.launchAtLogin())
        #expect(try !store.alwaysPastePlainText())
        #expect(try store.fileStorageMode() == .reference)
        #expect(try !store.pasteImagesAsFiles())
        #expect(try !store.soundEffectsEnabled())
        #expect(try store.showMenuBarIcon())
        #expect(try store.showPutDuringScreenSharing())

        let baseline = try store.projectionSnapshot()
        model.setLaunchAtLoginEnabled(false)
        model.setAlwaysPastePlainText(true)
        model.setFileStorageMode(.storeCopies)
        model.setPasteImagesAsFiles(true)
        model.setSoundEffectsEnabled(true)
        model.setShowMenuBarIcon(false)
        model.setShowPutDuringScreenSharing(false)
        #expect(try store.projectionSnapshot() == baseline)

        model.setHistoryCapacity(10_000)
        #expect(try store.projectionSnapshot().historyCapacity == 10_000)

        let reloaded = GeneralSettingsFixtures.makeModel(store: store, launch: launch)
        #expect(!reloaded.launchAtLoginEnabled)
        #expect(reloaded.alwaysPastePlainText)
        #expect(reloaded.fileStorageMode == .storeCopies)
        #expect(reloaded.pasteImagesAsFiles)
        #expect(reloaded.soundEffectsEnabled)
        #expect(!reloaded.showMenuBarIcon)
        #expect(!reloaded.showPutDuringScreenSharing)
        #expect(reloaded.historyCapacity == 10_000)
    }

    @Test func launchAtLoginUsesServiceAndReflectsActualAndFailedStatus() throws {
        let store = try StorageFixtures.makeStore()
        let service = FakeLaunchAtLoginService(isEnabled: false)
        let model = GeneralSettingsFixtures.makeModel(store: store, launch: service)
        #expect(model.launchAtLoginEnabled)
        #expect(service.setCalls == [true])

        model.setLaunchAtLoginEnabled(false)
        #expect(!model.launchAtLoginEnabled)
        #expect(service.setCalls == [true, false])
        #expect(try !store.launchAtLogin())

        model.setLaunchAtLoginEnabled(true)
        #expect(model.launchAtLoginEnabled)
        #expect(service.setCalls == [true, false, true])

        let failingStore = try StorageFixtures.makeStore()
        let failing = FakeLaunchAtLoginService(isEnabled: false)
        failing.failsSet = true
        let failingModel = GeneralSettingsFixtures.makeModel(store: failingStore, launch: failing)
        #expect(!failingModel.launchAtLoginEnabled)
        #expect(try !failingStore.launchAtLogin())
        failingModel.setLaunchAtLoginEnabled(true)
        #expect(!failingModel.launchAtLoginEnabled)

        let storedStore = try StorageFixtures.makeStore()
        try storedStore.setLaunchAtLogin(true)
        let offService = FakeLaunchAtLoginService(isEnabled: false)
        let reflected = GeneralSettingsFixtures.makeModel(store: storedStore, launch: offService)
        #expect(!reflected.launchAtLoginEnabled)
        #expect(try !storedStore.launchAtLogin())
        #expect(offService.setCalls.isEmpty)
    }

    @Test func directPasteWiringCoversSupportedUnsupportedAndAccessibilityStates() throws {
        let harness = try DirectPasteHarness()
        let model = GeneralSettingsFixtures.makeModel(
            store: harness.store,
            directPaste: harness.coordinator
        )
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(model.directPaste.isSupported)
        #expect(model.directPaste.isEnabled)
        #expect(!model.directPaste.isRowDisabled)
        #expect(model.directPaste.canToggle)

        model.refreshDirectPasteStatus()
        #expect(harness.accessibility.isTrustedCalls == 1)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(
            model.directPaste.accessibilityStatusText == "Accessibility permission needed"
        )
        #expect(model.directPaste.openSystemSettingsButtonTitle == "Open System Settings…")

        model.setDirectPasteEnabled(false)
        #expect(try !harness.store.directPasteEnabled())
        #expect(model.directPaste.accessibilityStatusText == nil)
        let checksAfterOff = harness.accessibility.isTrustedCalls
        model.refreshDirectPasteStatus()
        #expect(harness.accessibility.isTrustedCalls == checksAfterOff)
        model.openAccessibilitySystemSettings()
        #expect(harness.openSettingsCalls.callCount == 1)

        harness.accessibility.trusted = false
        harness.accessibility.promptResult = false
        model.setDirectPasteEnabled(true)
        #expect(try harness.store.directPasteEnabled())
        #expect(harness.accessibility.promptCalls == 1)
        #expect(
            model.directPaste.accessibilityStatusText == "Accessibility permission needed"
        )

        harness.accessibility.trusted = true
        model.refreshDirectPasteStatus()
        #expect(model.directPaste.accessibilityStatusText == nil)
        #expect(model.directPaste.openSystemSettingsButtonTitle == nil)

        let unsupported = try DirectPasteHarness(isSupported: false)
        let unsupportedModel = GeneralSettingsFixtures.makeModel(
            store: unsupported.store,
            directPaste: unsupported.coordinator
        )
        #expect(unsupportedModel.directPaste.isRowDisabled)
        #expect(!unsupportedModel.directPaste.canToggle)
        #expect(!unsupportedModel.directPaste.isSupported)
        #expect(unsupportedModel.directPaste.accessibilityStatusText == nil)
        unsupportedModel.setDirectPasteEnabled(true)
        unsupportedModel.refreshDirectPasteStatus()
        unsupportedModel.openAccessibilitySystemSettings()
        #expect(unsupported.accessibility.isTrustedCalls == 0)
        #expect(unsupported.accessibility.promptCalls == 0)
        #expect(unsupported.openSettingsCalls.callCount == 0)
    }

    @Test func alwaysPastePlainTextPersistsAndChangesCommitPlanningLive() async throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: GeneralSettingsFixtures.base))
        let snapshot = CaptureTestSupport.snapshot(
            text: "Hello",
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
            text: "Hello",
            snapshotPayload: try JSONEncoder().encode(snapshot),
            isSyncEligible: true,
            captureTime: GeneralSettingsFixtures.base,
            entryTime: GeneralSettingsFixtures.base,
            updatedAt: GeneralSettingsFixtures.base
        )
        try store.saveRegister(register)
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onAlwaysPastePlainTextChange: { overlay.alwaysPastePlainText = $0 }
        )
        let pasteboard = FakePasteboard()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        var flags: NSEvent.ModifierFlags = []
        let controller = OverlayController(
            store: overlay,
            menuController: AppMenuController(),
            commitExecutor: executor,
            modifierFlagsProvider: { flags }
        )

        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == snapshot)

        model.setAlwaysPastePlainText(true)
        #expect(try store.alwaysPastePlainText())
        #expect(overlay.alwaysPastePlainText)
        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

        model.setAlwaysPastePlainText(false)
        flags = .shift
        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == .plainText("Hello"))

        flags = []
        await controller.commit(register)?.value
        #expect(pasteboard.writtenSnapshots.last == snapshot)
    }

    @Test func menuBarVisibilityCallbackPersistsWhileHotKeysStayIndependent() throws {
        let store = try StorageFixtures.makeStore()
        let recorder = VisibilityRecorder()
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onMenuBarVisibilityChange: { recorder.record($0) }
        )
        let registrar = FakeHotKeyRegistrar()
        var activated = 0
        registrar.register(
            binding: .activatePutDefault,
            id: GlobalHotKeyID.activatePut
        ) {
            activated += 1
        }

        #expect(model.showMenuBarIcon)
        model.setShowMenuBarIcon(false)
        #expect(!model.showMenuBarIcon)
        #expect(try !store.showMenuBarIcon())
        #expect(recorder.values == [false])
        model.setShowMenuBarIcon(true)
        #expect(try store.showMenuBarIcon())
        #expect(recorder.values == [false, true])

        registrar.fire(id: GlobalHotKeyID.activatePut)
        #expect(activated == 1)
        #expect(registrar.unregisteredIDs.isEmpty)
    }

    @Test func historyCapacitySnapsTrimImmediatelyAndPreserveCustomRegisterBins() throws {
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: GeneralSettingsFixtures.base))
        let custom = try store.createRegisterBin(
            name: "Keep",
            color: .blue,
            at: GeneralSettingsFixtures.base
        )
        for index in 0..<105 {
            _ = try GeneralSettingsFixtures.saveText(
                "item \(index)",
                on: RegisterBinIdentifiers.clipboardHistory,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        for index in 0..<3 {
            _ = try GeneralSettingsFixtures.saveText(
                "custom \(index)",
                on: custom.id,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        let model = GeneralSettingsFixtures.makeModel(store: store)
        #expect(HistoryCapacity.allowedCounts == [100, 1_000, 10_000, 100_000])
        #expect(HistoryCapacity.labels == ["100", "1,000", "10,000", "100,000"])
        #expect(model.historyCapacity == 1_000)
        #expect(model.historyCapacityIndex == 1)

        model.setHistoryCapacityIndex(0)
        #expect(model.historyCapacity == 100)
        #expect(try store.historyCapacity() == 100)
        let history = try store.clipboardHistoryRegisters()
        #expect(history.count == 100)
        #expect(history.first?.text == "item 104")
        #expect(history.last?.text == "item 5")
        #expect(try store.registers(onRegisterBin: custom.id).count == 3)

        for index in 105..<110 {
            _ = try GeneralSettingsFixtures.saveText(
                "item \(index)",
                on: RegisterBinIdentifiers.clipboardHistory,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        try store.applyRemoteHistoryCapacity(100, updatedAt: GeneralSettingsFixtures.base)
        #expect(try store.clipboardHistoryRegisters().count == 100)

        for index in 110..<115 {
            _ = try GeneralSettingsFixtures.saveText(
                "item \(index)",
                on: RegisterBinIdentifiers.clipboardHistory,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        try store.setHistoryCapacity(100)
        #expect(try store.clipboardHistoryRegisters().count == 100)
        #expect(try store.registers(onRegisterBin: custom.id).count == 3)
    }

    @Test func clearClipboardHistoryConfirmCopyDeletesOnlyHistoryAndRefreshesOverlay() async throws {
        #expect(ClearClipboardHistoryCopy.message.contains("this device's Clipboard History"))
        #expect(ClearClipboardHistoryCopy.message.contains("Custom Bins are untouched"))
        let store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: GeneralSettingsFixtures.base))
        let custom = try store.createRegisterBin(
            name: "Keep",
            color: .green,
            at: GeneralSettingsFixtures.base
        )
        for index in 0..<3 {
            _ = try GeneralSettingsFixtures.saveText(
                "history \(index)",
                on: RegisterBinIdentifiers.clipboardHistory,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        for index in 0..<2 {
            _ = try GeneralSettingsFixtures.saveText(
                "custom \(index)",
                on: custom.id,
                at: GeneralSettingsFixtures.base.addingTimeInterval(Double(index)),
                in: store
            )
        }
        let overlay = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        await overlay.presentForTesting()
        overlay.selectNext()
        #expect(overlay.selectedRegister != nil)
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onDataChange: { overlay.reloadRegisters() }
        )

        #expect(model.clearClipboardHistory() == 3)
        await overlay.loadVisibleRegistersForTesting()
        #expect(try store.clipboardHistoryRegisters().isEmpty)
        #expect(try store.registers(onRegisterBin: custom.id).map(\.text) == ["custom 1", "custom 0"])
        #expect(overlay.activeRegisterBinID == RegisterBinIdentifiers.clipboardHistory)
        #expect(overlay.registers.isEmpty)
        #expect(overlay.selectedRegisterID == nil)
        #expect(overlay.emptyState == .clipboardHistory)
        #expect(model.clearClipboardHistory() == 0)

        _ = try GeneralSettingsFixtures.saveText(
            "history again",
            on: RegisterBinIdentifiers.clipboardHistory,
            at: GeneralSettingsFixtures.base.addingTimeInterval(20),
            in: store
        )
        await overlay.presentForTesting()
        overlay.selectRegisterBin(id: custom.id)
        await overlay.loadVisibleRegistersForTesting()
        #expect(model.clearClipboardHistory() == 1)
        await overlay.loadVisibleRegistersForTesting()
        #expect(overlay.activeRegisterBinID == custom.id)
        #expect(overlay.registers.map(\.text) == ["custom 1", "custom 0"])
        #expect(try store.clipboardHistoryRegisters().isEmpty)
    }

    @Test func privacyRowReflectsAccessControllerStatusAndOpensSettingsWhenAvailable() throws {
        let access = FakePasteboardAccessProvider(status: .notRequestedYet)
        let recorder = PasteboardSettingsOpenRecorder()
        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            openSystemSettings: { recorder.record() }
        )
        let store = try StorageFixtures.makeStore()
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            accessController: controller
        )
        #expect(model.pasteboardAccessSettings.statusLabel == "Not requested yet")
        #expect(model.pasteboardAccessSettings.openSystemSettingsButtonTitle == nil)

        access.status = .asksEachTime
        #expect(controller.refresh())
        #expect(model.pasteboardAccessSettings.statusLabel == "Asks each time")
        #expect(
            model.pasteboardAccessSettings.openSystemSettingsButtonTitle == "Open System Settings…"
        )
        model.openPasteboardSystemSettings()
        #expect(recorder.callCount == 1)

        access.status = .denied
        #expect(controller.refresh())
        #expect(model.pasteboardAccessSettings.statusLabel == "Denied")
        model.openPasteboardSystemSettings()
        #expect(recorder.callCount == 2)

        access.status = .allowed
        #expect(controller.refresh())
        #expect(model.pasteboardAccessSettings.statusLabel == "Allowed")
        #expect(model.pasteboardAccessSettings.openSystemSettingsButtonTitle == nil)
        model.openPasteboardSystemSettings()
        #expect(recorder.callCount == 2)
    }

    @Test func storageModeModelSetsFutureOnlyCaptures() async throws {
        let root = try FileTestFixtures.makeTempDirectory()
        let firstFile = try FileTestFixtures.writeFile("first.txt", in: root)
        let secondFile = try FileTestFixtures.writeFile("second.txt", in: root)
        let harness = try FileCaptureHarness(readsStorageModeFromStore: true)
        let model = GeneralSettingsFixtures.makeModel(store: harness.store)
        #expect(model.fileStorageMode == .reference)

        let firstID = try #require(
            (await harness.copySnapshot(FileTestFixtures.snapshot(files: [firstFile])))?.registerID
        )
        model.setFileStorageMode(.storeCopies)
        #expect(try harness.store.fileStorageMode() == .storeCopies)
        let secondID = try #require(
            (await harness.copySnapshot(
                FileTestFixtures.snapshot(files: [secondFile]),
                at: CaptureTestSupport.baseTime.addingTimeInterval(1)
            ))?.registerID
        )
        #expect(try harness.store.register(id: firstID)?.localMetadata?.storageMode == .reference)
        #expect(
            try harness.store.register(id: secondID)?.localMetadata?.storageMode == .storeCopies
        )
    }

    @Test func settingsTabsAndSyncPresentationMatchSpec() {
        #expect(
            SettingsTab.allCases.map(\.title)
                == ["General", "Shortcuts", "Rules", "Sync", "MCP", "Updates"]
        )
        #expect(SettingsTab.updates.rawValue == "updates")
        #expect(SettingsTab.resolve(rawValue: "updates") == .updates)
        #expect(SettingsTab.resolve(rawValue: "mcp") == .mcp)
        #expect(SettingsTab.resolve(rawValue: "retired-tab") == .general)
        #expect(UpdatePresentation.releaseHistoryURL.absoluteString == "https://github.com/BrandonRoehl/Put/releases")
        #expect(SettingsTab.allCases.allSatisfy { !$0.symbolName.isEmpty })
        #expect(SyncSettingsPresentation.title == "Enable iCloud Sync")
        #expect(SyncSettingsPresentation.statusTitle == "Status")
        #expect(!SyncSettingsPresentation.defaultIsEnabled)
        #expect(SyncSettingsPresentation.showsAutomaticStatus)
        #expect(!SyncSettingsPresentation.showsSynchronizeNow)
        #expect(!SyncSettingsPresentation.showsLastSync)
        #expect(!SyncSettingsPresentation.showsTransferProgress)
        #expect(!SyncSettingsPresentation.showsConflictPrompt)
    }
}
