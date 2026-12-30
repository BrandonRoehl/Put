import Foundation

@testable import Put

enum FakeBookmarkError: Error {
    case creationFailed
    case resolutionFailed
}

nonisolated final class FakeBookmarkProvider: BookmarkProviding {
    struct Entry {
        var url: URL
        var isStale = false
    }

    var entries: [Data: Entry] = [:]
    var failCreation = false
    var failCreationOnIndex: Int?
    var failResolutionTokens: Set<Data> = []
    var startAccessResult = true
    private(set) var accessStarts: [URL] = []
    private(set) var accessStops: [URL] = []
    private(set) var creationMainThreadFlags: [Bool] = []
    private(set) var createdURLs: [URL] = []
    private(set) var accessStartOnMainThreads: [Bool] = []
    private(set) var accessStopOnMainThreads: [Bool] = []
    private var nextID = 0
    private var creationCount = 0

    func createBookmark(for url: URL) throws -> Data {
        let index = creationCount
        creationCount += 1
        creationMainThreadFlags.append(Thread.isMainThread)
        if failCreation || failCreationOnIndex == index {
            throw FakeBookmarkError.creationFailed
        }
        let data = Data("fake-bookmark-\(nextID)-\(url.lastPathComponent)".utf8)
        nextID += 1
        entries[data] = Entry(url: url)
        createdURLs.append(url)
        return data
    }

    func resolve(_ data: Data) throws -> BookmarkResolution {
        if failResolutionTokens.contains(data) {
            throw FakeBookmarkError.resolutionFailed
        }
        guard let entry = entries[data] else {
            throw FakeBookmarkError.resolutionFailed
        }
        return BookmarkResolution(url: entry.url, isStale: entry.isStale)
    }

    func startAccessing(_ url: URL) -> Bool {
        accessStarts.append(url)
        accessStartOnMainThreads.append(testIsMainThread())
        return startAccessResult
    }

    func stopAccessing(_ url: URL) {
        accessStops.append(url)
        accessStopOnMainThreads.append(testIsMainThread())
    }

    func url(forBookmark data: Data) -> URL? {
        entries[data]?.url
    }
}

final class StorageModeBox {
    var mode: FileStorageMode
    init(_ mode: FileStorageMode) {
        self.mode = mode
    }
}

final class FileCaptureHarness {
    let store: any PutStore
    let pasteboard: FakePasteboard
    let clock: FakeClipboardClock
    let sourceApps: FakeFrontmostAppProvider
    let secureInput: FakeSecureInputProvider
    let bookmarks: FakeBookmarkProvider
    let managedStore: ManagedFileStore
    let fileReferences: LocalFileReferenceService
    let modeBox: StorageModeBox
    let processor: RegisterCaptureProcessor
    let monitor: ClipboardMonitor
    let notices: NoticeRecorder

    init(
        rules: CaptureRules = .standard,
        byteCap: Int = RegisterByteAccounting.maxPersistedBytes,
        storageMode: FileStorageMode = .reference,
        readsStorageModeFromStore: Bool = false,
        store providedStore: (any PutStore)? = nil
    ) throws {
        if let providedStore {
            store = providedStore
        } else {
            let swiftStore = try StorageFixtures.makeStore()
            try swiftStore.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
            store = swiftStore
        }
        pasteboard = FakePasteboard()
        clock = FakeClipboardClock()
        sourceApps = FakeFrontmostAppProvider()
        sourceApps.app = CaptureTestSupport.safari
        secureInput = FakeSecureInputProvider()
        bookmarks = FakeBookmarkProvider()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutManagedTests-\(UUID().uuidString)", isDirectory: true)
        managedStore = ManagedFileStore(rootURL: root)
        fileReferences = LocalFileReferenceService(
            bookmarks: bookmarks,
            managed: managedStore
        )
        modeBox = StorageModeBox(storageMode)
        let storeForMode = store
        let modeProvider: () -> FileStorageMode =
            readsStorageModeFromStore
            ? { (try? storeForMode.fileStorageMode()) ?? .reference }
            : { [modeBox] in modeBox.mode }
        processor = RegisterCaptureProcessor(
            store: store,
            rules: rules,
            secureInput: secureInput,
            byteCap: byteCap,
            fileReferences: fileReferences,
            storageModeProvider: modeProvider
        )
        monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            clock: clock,
            sourceAppProvider: sourceApps,
            processor: processor
        )
        notices = NoticeRecorder()
        let notices = self.notices
        monitor.onNotice = { notices.record($0) }
    }

    var storageMode: FileStorageMode {
        get { modeBox.mode }
        set { modeBox.mode = newValue }
    }

    var managedChildren: [URL] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: managedStore.rootURL.path) else { return [] }
        return
            (try? fileManager.contentsOfDirectory(
                at: managedStore.rootURL,
                includingPropertiesForKeys: nil
            )) ?? []
    }

    @discardableResult
    func copySnapshot(
        _ snapshot: PasteboardSnapshot,
        at date: Date = CaptureTestSupport.baseTime,
        app: SourceApp? = CaptureTestSupport.safari
    ) async -> CaptureOutcome? {
        clock.nowDate = date
        sourceApps.app = app
        pasteboard.provide(snapshot)
        return await monitor.pollOnce()
    }
}
