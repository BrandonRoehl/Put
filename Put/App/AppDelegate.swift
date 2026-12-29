import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayStore: OverlayStore?
    private var menuController: AppMenuController?
    private var overlayController: OverlayController?
    private var statusItemController: StatusItemController?
    private var clipboardMonitor: ClipboardMonitor?
    private var pasteboardAccessController: PasteboardAccessController?
    private var toastController: ToastController?
    private var hotKeyCenter: GlobalHotKeyCenter?
    private var directPaste: DirectPasteCoordinator?
    private var generalSettingsModel: GeneralSettingsModel?
    private var captureRulesModel: CaptureRulesModel?
    private var shortcutsSettingsModel: ShortcutsSettingsModel?
    private var syncSettingsModel: SyncSettingsModel?
    let settingsSceneModel = SettingsSceneModel()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchReason = LaunchReason.current()
        let store = Self.makeCanonicalStore()
        do {
            if try store.putboard(id: PutboardIdentifiers.clipboardHistory) == nil {
                try store.savePutboard(.clipboardHistory(updatedAt: Date()))
            }
        } catch {
            NSLog("Put: failed to prepare Clipboard History: \(error)")
        }

        let menuController = AppMenuController { [weak self] in
            self?.showSettings()
        }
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

        let toastController = ToastController()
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
            soundPlayer: GatedCommitSoundPlayer(store: store)
        )

        let directPaste = DirectPasteCoordinator(
            commitExecutor: commitExecutor,
            store: store,
            isSupported: DirectPasteSupport.isSupported,
            accessibility: SystemAccessibilityTrustProvider(),
            pasteKeystroke: SystemPasteKeystrokePoster(),
            clock: clock
        )
        self.directPaste = directPaste

        let overlayStore = OverlayStore(store: store, fileReferences: fileReferences)
        overlayStore.alwaysPastePlainText =
            (try? store.alwaysPastePlainText()) ?? GeneralSettingDefaults.alwaysPastePlainText
        self.overlayStore = overlayStore

        let syncModel = Self.makeSyncModel(store: store) { [weak self] in
            self?.overlayStore?.reloadRegisters()
            self?.generalSettingsModel?.refreshFromStore()
        }
        self.syncSettingsModel = syncModel
        overlayStore.onStoreMutated = { [weak self] in
            self?.syncSettingsModel?.refreshNow()
        }
        monitor.onOutcome = { [weak self, weak overlayStore] outcome in
            switch outcome {
            case .captured, .coalesced:
                overlayStore?.reloadRegisters()
                self?.syncSettingsModel?.refreshNow()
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
            plainTextModifier: (try? store.plainTextModifier()) ?? .shift,
            quickPasteModifier: (try? store.quickPasteModifier()) ?? .command,
            quickPasteRegistrar: hotKeyCenter
        )
        self.overlayController = overlayController
        overlayStore.onCommit = { [weak overlayController] register in
            overlayController?.commit(register)
        }

        let statusItemController = StatusItemController(
            menuController: menuController,
            isVisible: (try? store.showMenuBarIcon()) ?? GeneralSettingDefaults.showMenuBarIcon
        ) { [weak overlayController] in
            overlayController?.toggle()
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
            onDataChange: { [weak self, weak overlayStore] in
                overlayStore?.reloadRegisters()
                self?.syncSettingsModel?.refreshNow()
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
                case .showNextPutboard:
                    overlayController?.showNextPutboard()
                case .showPreviousPutboard:
                    overlayController?.showPreviousPutboard()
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
        settingsSceneModel.generalModel = settingsModel
        settingsSceneModel.shortcutsModel = shortcutsModel
        settingsSceneModel.rulesModel = rulesModel
        settingsSceneModel.syncModel = syncModel

        accessController.start()
        monitor.start()

        if launchReason == .manual {
            overlayController.present(preferClipboardHistory: true)
        }
        Task { [weak syncModel] in
            await syncModel?.restoreIfNeeded()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        pasteboardAccessController?.stop()
        clipboardMonitor?.stop()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        syncSettingsModel?.refreshNow()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func showSettings() {
        NSApp.activate(ignoringOtherApps: true)
        if let settingsItem = Self.swiftUISettingsMenuItem(),
            let action = settingsItem.action,
            NSApp.sendAction(action, to: settingsItem.target, from: settingsItem)
        {
            return
        }
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }

    private static func swiftUISettingsMenuItem() -> NSMenuItem? {
        let items =
            NSApp.mainMenu?.items.flatMap { item in
                item.submenu?.items ?? [item]
            } ?? []
        return items.first { item in
            item.keyEquivalent == ","
                && item.keyEquivalentModifierMask.contains(.command)
        }
    }

    private static func managedFilesRoot() -> URL {
        let base =
            (try? FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Put/ManagedFiles", isDirectory: true)
    }

    private static func makeCanonicalStore() -> SwiftDataPutStore {
        do {
            let fileManager = FileManager.default
            let baseURL = try fileManager.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let directory = baseURL.appendingPathComponent("Put", isDirectory: true)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let storeURL = directory.appendingPathComponent("PutLocal.store")
            return try SwiftDataPutStore(
                configuration: PutStoreConfiguration.canonical(url: storeURL)
            )
        } catch {
            NSLog("Put: failed to open persistent store, using in-memory store: \(error)")
            do {
                return try SwiftDataPutStore(
                    configuration: PutStoreConfiguration.canonical(inMemory: true)
                )
            } catch {
                fatalError("Put could not create an in-memory canonical store: \(error)")
            }
        }
    }
}
