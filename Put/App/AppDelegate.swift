import AppKit
import Foundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var overlayStore: OverlayStore?
    private var menuController: AppMenuController?
    private var overlayController: OverlayController?
    private var statusItemController: StatusItemController?
    private var clipboardMonitor: ClipboardMonitor?
    private var toastController: ToastController?
    private var hotKeyCenter: GlobalHotKeyCenter?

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

        let menuController = AppMenuController()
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
        let monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            clock: clock,
            sourceAppProvider: WorkspaceFrontmostAppProvider(),
            processor: processor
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
            }
        )

        let overlayStore = OverlayStore(store: store, fileReferences: fileReferences)
        self.overlayStore = overlayStore
        monitor.onOutcome = { [weak overlayStore] outcome in
            switch outcome {
            case .captured, .coalesced:
                overlayStore?.reloadRegisters()
            default:
                break
            }
        }

        let overlayController = OverlayController(
            store: overlayStore,
            menuController: menuController,
            commitExecutor: commitExecutor
        )
        self.overlayController = overlayController
        overlayStore.onCommit = { [weak overlayController] register in
            overlayController?.commit(register)
        }

        let statusItemController = StatusItemController(
            menuController: menuController
        ) { [weak overlayController] in
            overlayController?.toggle()
        }
        self.statusItemController = statusItemController

        let hotKeyCenter = GlobalHotKeyCenter()
        self.hotKeyCenter = hotKeyCenter
        hotKeyCenter.register(binding: .activatePutDefault, id: 1) { [weak overlayController] in
            overlayController?.toggle()
        }

        monitor.start()

        if launchReason == .manual {
            overlayController.present()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        clipboardMonitor?.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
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
