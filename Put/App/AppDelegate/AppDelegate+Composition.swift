import AppKit
import Foundation

extension AppDelegate {
    #if DEBUG
    private func launchUITestOverlay() {
        let services = PutAppServices.shared
        do {
            try services.prepare()
            try services.store.createRegisterBin(name: "UI Test Bin", color: .red, at: Date())
            if ProcessInfo.processInfo.arguments.contains("--ui-testing-overflow") {
                for index in 0..<32 {
                    try services.store.createRegisterBin(
                        name: "Overflow Register Bin \(index)",
                        color: .red,
                        at: Date()
                    )
                }
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-testing-long-preview") {
                let date = Date(timeIntervalSince1970: 100)
                let text = String(repeating: "ordinary line\n", count: 10_000) + "late match marker"
                try services.store.saveRegister(
                    RegisterSnapshot(
                        id: UUID(),
                        registerBinID: RegisterBinIdentifiers.clipboardHistory,
                        kind: .text,
                        text: text,
                        sourceAppName: "Long Preview",
                        snapshotPayload: try JSONEncoder().encode(PasteboardSnapshot.plainText(text)),
                        captureTime: date,
                        entryTime: date,
                        updatedAt: date
                    )
                )
            }
            if ProcessInfo.processInfo.arguments.contains("--ui-testing-drag") {
                for (index, name) in ["Drag Alpha", "Drag Beta"].enumerated() {
                    let date = Date(timeIntervalSince1970: TimeInterval(100 + index))
                    let text = "UI test content \(name)"
                    try services.store.saveRegister(
                        RegisterSnapshot(
                            id: UUID(),
                            registerBinID: RegisterBinIdentifiers.clipboardHistory,
                            kind: .text,
                            text: text,
                            sourceAppName: name,
                            snapshotPayload: try JSONEncoder().encode(PasteboardSnapshot.plainText(text)),
                            captureTime: date,
                            entryTime: date,
                            updatedAt: date
                        )
                    )
                }
            }
        } catch {
            fatalError("Could not prepare UI test store: \(error)")
        }
        let store = services.store
        let overlayStore = OverlayStore(
            store: store,
            loader: SwiftDataRegisterLoader(container: store.container)
        )
        let menuController = AppMenuController { [weak self] in self?.showSettings() }
        let hotKeys = GlobalHotKeyCenter()
        hotKeyCenter = hotKeys
        let toastController = ToastController()
        let executor = CommitExecutor(
            pasteboard: SystemPasteboardAdapter(),
            toastPresenter: toastController,
            recordOwnWrite: { _ in }
        )
        let controller = OverlayController(
            store: overlayStore,
            menuController: menuController,
            commitExecutor: executor,
            quickPasteRegistrar: hotKeys
        )
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-activate") {
            hotKeys.register(binding: .activatePutDefault, id: GlobalHotKeyID.activatePut) {
                [weak controller] in controller?.toggle()
            }
        }
        self.overlayStore = overlayStore
        self.menuController = menuController
        self.toastController = toastController
        self.overlayController = controller
        controller.present(preferClipboardHistory: true)
    }
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            launchUITestOverlay()
            return
        }
        #endif
        let launchReason = LaunchReason.current()
        let services = PutAppServices.shared
        let store = services.store
        let imageExporter =
            services.imageExporter
            ?? LocalImageFileExporter(rootURL: Self.imageExportsRoot())
        do {
            try services.prepare()
        } catch {
            NSLog("Put: failed to prepare Clipboard History: \(error)")
        }
        do {
            imageExporter.sweepOrphanExports(keeping: try store.registerIDs())
        } catch {
            NSLog("Put: failed to sweep image exports: \(error)")
        }

        #if PUT_SPARKLE_SUPPORTED
            let updateController = UpdateComposition.makeController()
            self.updateController = updateController
            let menuController = AppMenuController(updateController: updateController) {
                [weak self] in
                self?.showSettings()
            }
        #else
            let menuController = AppMenuController { [weak self] in
                self?.showSettings()
            }
        #endif
        self.menuController = menuController

        let pasteboard = SystemPasteboardAdapter()
        let clock = SystemClipboardClock()
        let fileReferences = LocalFileReferenceService(
            bookmarks: SystemSecurityScopedBookmarkProvider(),
            managed: ManagedFileStore(rootURL: Self.managedFilesRoot())
        )
        let processor = RegisterCaptureProcessor(
            store: store,
            rules: .standard,
            secureInput: SystemSecureInputProvider(),
            fileReferences: fileReferences,
            storageModeProvider: {
                (try? store.fileStorageMode()) ?? .reference
            }
        )
        let rulesModel = CaptureRulesModel(
            store: store,
            onRulesChange: { [weak processor] rules in
                processor?.rules = rules
            }
        )
        processor.rules = rulesModel.captureRules
        self.captureRulesModel = rulesModel
        let accessProvider = SystemPasteboardAccessProvider()
        let accessController = PasteboardAccessController(
            provider: accessProvider,
            clock: clock
        )
        self.pasteboardAccessController = accessController

        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            clock: clock,
            sourceAppProvider: WorkspaceFrontmostAppProvider(),
            processor: processor,
            accessProvider: accessProvider
        )
        self.clipboardMonitor = monitor

        let screenSharingVisibility = ScreenSharingVisibilityController(
            isVisibleInCapture: (try? store.showPutDuringScreenSharing())
                ?? GeneralSettingDefaults.showPutDuringScreenSharing
        )
        let toastController = ToastController(
            screenSharingVisibility: screenSharingVisibility
        )
        self.toastController = toastController
        monitor.onNotice = { [weak toastController] spec in
            toastController?.show(spec)
        }

        let commitExecutor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: toastController,
            recordOwnWrite: { [weak monitor] changeCount in
                monitor?.recordOwnWrite(changeCount: changeCount)
            },
            soundPlayer: GatedCommitSoundPlayer(store: store),
            imageExportMaintenance: imageExporter
        )

        let directPaste = DirectPasteCoordinator(
            commitExecutor: commitExecutor,
            store: store,
            imageExporter: imageExporter,
            isSupported: DirectPasteSupport.isSupported,
            accessibility: SystemAccessibilityTrustProvider(),
            pasteKeystroke: SystemPasteKeystrokePoster(),
            clock: clock
        )
        self.directPaste = directPaste

        let registerLoader = SwiftDataRegisterLoader(
            container: store.container,
            fileReferences: fileReferences,
            search: store.search
        )
        let overlayStore = OverlayStore(
            store: store,
            fileReferences: fileReferences,
            loader: registerLoader,
            imageExporter: imageExporter
        )
        overlayStore.onNotice = { [weak toastController] spec in
            toastController?.show(spec)
        }
        overlayStore.alwaysPastePlainText =
            (try? store.alwaysPastePlainText()) ?? GeneralSettingDefaults.alwaysPastePlainText
        self.overlayStore = overlayStore

        let syncModel = Self.makeSyncModel(store: store) { [weak self] in
            self?.overlayStore?.reloadRegisters()
            self?.generalSettingsModel?.refreshFromStore()
        }
        self.syncSettingsModel = syncModel
        overlayStore.onStoreMutated = {
            services.refreshSyncProjection()
        }
        monitor.onOutcome = { [weak overlayStore] outcome in
            switch outcome {
            case .captured, .coalesced:
                overlayStore?.reloadRegisters(preservingPreview: true)
                services.refreshSyncProjection()
            default:
                break
            }
        }

        let hotKeyCenter = GlobalHotKeyCenter()
        self.hotKeyCenter = hotKeyCenter
        let overlayController = OverlayController(
            store: overlayStore,
            menuController: menuController,
            commitExecutor: commitExecutor,
            directPaste: directPaste,
            accessController: accessController,
            screenSharingVisibility: screenSharingVisibility,
            plainTextModifier: (try? store.plainTextModifier()) ?? .shift,
            quickPasteModifier: (try? store.quickPasteModifier()) ?? .command,
            quickPasteRegistrar: hotKeyCenter
        )
        self.overlayController = overlayController
        overlayStore.onCommit = { [weak overlayController] register in
            overlayController?.commit(register, canCommitValidated: true)
        }

        let statusItemController = StatusItemController(
            menuController: menuController,
            isVisible: (try? store.showMenuBarIcon()) ?? GeneralSettingDefaults.showMenuBarIcon
        ) { [weak overlayController] in
            overlayController?.handleStatusItemClick()
        }
        self.statusItemController = statusItemController

        let settingsModel = GeneralSettingsModel(
            store: store,
            launchAtLoginService: SystemLaunchAtLoginService(),
            directPasteCoordinator: directPaste,
            accessController: accessController,
            onAlwaysPastePlainTextChange: { [weak overlayStore] enabled in
                overlayStore?.alwaysPastePlainText = enabled
            },
            onMenuBarVisibilityChange: { [weak statusItemController] visible in
                statusItemController?.setVisible(visible)
            },
            onScreenSharingVisibilityChange: { visible in
                screenSharingVisibility.isVisibleInCapture = visible
            },
            onDataChange: {
                services.notifyStoreMutated()
            }
        )
        self.generalSettingsModel = settingsModel
        let shortcutsModel = ShortcutsSettingsModel(
            store: store,
            registrar: hotKeyCenter,
            onHotKeyAction: { [weak overlayController] action in
                switch action {
                case .activatePut:
                    overlayController?.toggle()
                case .showNextRegisterBin:
                    overlayController?.showNextRegisterBin()
                case .showPreviousRegisterBin:
                    overlayController?.showPreviousRegisterBin()
                }
            },
            onQuickPasteModifierChange: { [weak overlayController] modifier in
                overlayController?.quickPasteModifier = modifier
            },
            onPlainTextModifierChange: { [weak overlayController] modifier in
                overlayController?.plainTextModifier = modifier
            }
        )
        self.shortcutsSettingsModel = shortcutsModel
        services.configureRefreshHooks(
            reloadOverlay: { [weak overlayStore] in
                overlayStore?.reloadRegisters()
            },
            refreshSync: { [weak syncModel] in
                syncModel?.requestRefresh()
            },
            presentOverlay: { [weak overlayController] in
                overlayController?.present()
            }
        )
        let mcpModel = MCPSettingsModel(
            store: store,
            access: services.access,
            now: services.now,
            onStoreMutated: {
                services.notifyStoreMutated()
            }
        )
        self.mcpSettingsModel = mcpModel
        #if PUT_SPARKLE_SUPPORTED
            settingsSceneModel.content = SettingsSceneContent(
                generalModel: settingsModel,
                shortcutsModel: shortcutsModel,
                rulesModel: rulesModel,
                syncModel: syncModel,
                mcpModel: mcpModel,
                updateController: updateController
            )
        #else
            settingsSceneModel.content = SettingsSceneContent(
                generalModel: settingsModel,
                shortcutsModel: shortcutsModel,
                rulesModel: rulesModel,
                syncModel: syncModel,
                mcpModel: mcpModel
            )
        #endif

        accessController.start()
        monitor.start()
        #if PUT_SPARKLE_SUPPORTED
            self.updateController?.start()
            if launchReason == .manual {
                self.updateController?.handleInteractiveUse()
            }
        #endif

        if launchReason == .manual {
            overlayController.present(preferClipboardHistory: true)
        }
        Task { [weak syncModel] in
            await syncModel?.restoreIfNeeded()
        }
        Task { [weak mcpModel] in
            await mcpModel?.restoreIfNeeded()
        }
    }
}
