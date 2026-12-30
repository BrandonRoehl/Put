import Foundation

/// Shared app-services object owned by both the app delegate and App Intents.
///
/// It owns the single canonical SwiftData store, the intent service, and the
/// overlay/sync refresh hooks. Intents obtain the same instance and never create
/// another SwiftData container. `prepare()` initializes Clipboard History and
/// services before intent work, including when a shortcut launches Put in the
/// background before the app delegate has finished composition.
@MainActor
final class PutAppServices {
    static let shared: PutAppServices = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            do {
                return PutAppServices(
                    store: try SwiftDataPutStore(
                        configuration: PutStoreConfiguration.canonical(inMemory: true)
                    )
                )
            } catch {
                fatalError("Could not create UI test store: \(error)")
            }
        }
        #endif
        let exporter = LocalImageFileExporter(rootURL: makeImageExportsRoot())
        return PutAppServices(
            store: makeCanonicalStore(imageExportMaintenance: exporter),
            access: LockedRegisterBinAccessProvider(),
            imageExporter: exporter
        )
    }()

    let store: SwiftDataPutStore
    let access: any RegisterBinAccessProviding
    let intentService: PutIntentService
    let now: () -> Date
    let imageExporter: LocalImageFileExporter?

    private(set) var isPrepared = false
    private(set) var hasPendingOpenPut = false

    private var reloadOverlayHook: (() -> Void)?
    private var refreshSyncHook: (() -> Void)?
    private var presentOverlayHook: (() -> Void)?

    init(
        store: SwiftDataPutStore,
        access: any RegisterBinAccessProviding = LockedRegisterBinAccessProvider(),
        now: @escaping () -> Date = Date.init,
        imageExporter: LocalImageFileExporter? = nil
    ) {
        self.store = store
        self.access = access
        self.now = now
        self.imageExporter = imageExporter
        self.intentService = PutIntentService(store: store, access: access, now: now)
        self.intentService.onStoreMutated = { [weak self] in
            self?.notifyStoreMutated()
        }
    }

    /// Ensures Clipboard History and shared services exist before UI or intent work.
    @discardableResult
    func prepare() throws -> SwiftDataPutStore {
        guard !isPrepared else { return store }
        do {
            if try store.registerBin(id: RegisterBinIdentifiers.clipboardHistory) == nil {
                try store.saveRegisterBin(.clipboardHistory(updatedAt: now()))
            }
            isPrepared = true
            return store
        } catch {
            throw PutIntentError.storageFailure
        }
    }

    /// Prepares services for an intent and returns the shared intent service.
    func preparedIntentService() throws -> PutIntentService {
        try prepare()
        return intentService
    }

    /// App delegate installs the existing presentation and refresh paths here.
    func configureRefreshHooks(
        reloadOverlay: @escaping () -> Void,
        refreshSync: @escaping () -> Void,
        presentOverlay: @escaping () -> Void
    ) {
        reloadOverlayHook = reloadOverlay
        refreshSyncHook = refreshSync
        presentOverlayHook = presentOverlay
        if hasPendingOpenPut {
            hasPendingOpenPut = false
            presentOverlay()
        }
    }

    /// Same shared refresh path used by UI mutations, captures, and intent mutations.
    func notifyStoreMutated() {
        reloadOverlayHook?()
        refreshSyncHook?()
    }

    func refreshOverlay() {
        reloadOverlayHook?()
    }

    func refreshSyncProjection() {
        refreshSyncHook?()
    }

    /// Opens the RegisterBin overlay through the app delegate's existing presentation path.
    /// Queues a single request if an intent runs before the delegate finishes composition.
    func openPut() {
        guard let presentOverlayHook else {
            hasPendingOpenPut = true
            return
        }
        presentOverlayHook()
    }

    static func makeImageExportsRoot() -> URL {
        let base =
            (try? FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )) ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Put/ImageExports", isDirectory: true)
    }

    static func makeCanonicalStore(
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) -> SwiftDataPutStore {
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
                configuration: PutStoreConfiguration.canonical(url: storeURL),
                imageExportMaintenance: imageExportMaintenance
            )
        } catch {
            NSLog("Put: failed to open persistent store, using in-memory store: \(error)")
            do {
                return try SwiftDataPutStore(
                    configuration: PutStoreConfiguration.canonical(inMemory: true),
                    imageExportMaintenance: imageExportMaintenance
                )
            } catch {
                fatalError("Put could not create an in-memory canonical store: \(error)")
            }
        }
    }
}
