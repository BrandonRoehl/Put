import Foundation
@testable import Put

final class FakePasteboard: PasteboardAdapter {
    var changeCount: Int = 0
    var snapshot: PasteboardSnapshot?
    var readError: PasteboardReadError?
    var writeError: PasteboardWriteError?
    var onRead: (() -> Void)?
    private(set) var readCount = 0
    private(set) var writtenSnapshots: [PasteboardSnapshot] = []
    private(set) var writesOnMainThread: [Bool] = []

    func provide(_ snapshot: PasteboardSnapshot?) {
        self.snapshot = snapshot
        changeCount += 1
    }

    func readSnapshot() throws -> PasteboardSnapshot? {
        readCount += 1
        onRead?()
        if let readError { throw readError }
        return snapshot
    }

    @discardableResult
    func write(_ snapshot: PasteboardSnapshot) throws -> Int {
        if let writeError { throw writeError }
        guard !snapshot.isEmpty else { throw PasteboardWriteError.emptySnapshot }
        writtenSnapshots.append(snapshot)
        writesOnMainThread.append(testIsMainThread())
        self.snapshot = snapshot
        changeCount += 1
        return changeCount
    }
}

final class FakeClipboardClock: ClipboardClock {
    var nowDate = CaptureTestSupport.baseTime
    private(set) var sleeps: [Duration] = []

    func now() -> Date {
        nowDate
    }

    func sleep(for duration: Duration) async throws {
        sleeps.append(duration)
    }
}

final class FakeFrontmostAppProvider: FrontmostAppProviding {
    var app: SourceApp?
    private(set) var requests = 0

    func frontmostApp() -> SourceApp? {
        requests += 1
        return app
    }
}

final class FakeSecureInputProvider: SecureInputProviding {
    var isSecureInputEnabled = false
}

final class FakeToastPresenter: ToastPresenting {
    private(set) var specs: [ToastSpec] = []
    var onShow: ((ToastSpec) -> Void)?

    func show(_ spec: ToastSpec) {
        specs.append(spec)
        onShow?(spec)
    }
}

final class NoticeRecorder {
    private(set) var specs: [ToastSpec] = []

    func record(_ spec: ToastSpec) {
        specs.append(spec)
    }
}

enum CaptureTestSupport {
    nonisolated static let baseTime = Date(timeIntervalSince1970: 1_700_000_000)
    nonisolated static let safari = SourceApp(bundleID: "com.apple.Safari", name: "Safari")
    nonisolated static let notes = SourceApp(bundleID: "com.apple.Notes", name: "Notes")

    static func snapshot(
        text: String,
        type: String = PasteboardTypeName.utf8PlainText,
        extraRepresentations: [PasteboardRepresentationSnapshot] = []
    ) -> PasteboardSnapshot {
        PasteboardSnapshot(
            items: [
                PasteboardItemSnapshot(
                    representations: [
                        PasteboardRepresentationSnapshot(type: type, data: Data(text.utf8))
                    ] + extraRepresentations
                )
            ]
        )
    }

    static func markerSnapshot(
        text: String,
        marker: String
    ) -> PasteboardSnapshot {
        snapshot(
            text: text,
            extraRepresentations: [
                PasteboardRepresentationSnapshot(type: marker, data: Data("1".utf8))
            ]
        )
    }
}

final class CaptureHarness {
    let store: SwiftDataPutStore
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
        accessProvider: (any PasteboardAccessProviding)? = nil,
        preparation: any RegisterCapturePreparing = RegisterCapturePreparer()
    ) throws {
        store = try StorageFixtures.makeStore()
        try store.saveRegisterBin(.clipboardHistory(updatedAt: CaptureTestSupport.baseTime))
        pasteboard = FakePasteboard()
        clock = FakeClipboardClock()
        sourceApps = FakeFrontmostAppProvider()
        sourceApps.app = CaptureTestSupport.safari
        secureInput = FakeSecureInputProvider()
        bookmarks = FakeBookmarkProvider()
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PutManagedCapture-\(UUID().uuidString)", isDirectory: true)
        managedStore = ManagedFileStore(rootURL: root)
        fileReferences = LocalFileReferenceService(bookmarks: bookmarks, managed: managedStore)
        modeBox = StorageModeBox(storageMode)
        processor = RegisterCaptureProcessor(
            store: store,
            rules: rules,
            secureInput: secureInput,
            byteCap: byteCap,
            fileReferences: fileReferences,
            storageModeProvider: { [modeBox] in modeBox.mode },
            preparation: preparation
        )
        monitor = ClipboardMonitor(
            pasteboard: pasteboard,
            clock: clock,
            sourceAppProvider: sourceApps,
            processor: processor,
            accessProvider: accessProvider
        )
        notices = NoticeRecorder()
        let notices = self.notices
        monitor.onNotice = { notices.record($0) }
    }

    @discardableResult
    func copy(
        _ text: String,
        at date: Date,
        app: SourceApp? = CaptureTestSupport.safari
    ) async -> CaptureOutcome? {
        clock.nowDate = date
        sourceApps.app = app
        pasteboard.provide(.plainText(text))
        return await monitor.pollOnce()
    }
}

final class OneShotClipboardClock: ClipboardClock {
    var nowDate = CaptureTestSupport.baseTime
    private(set) var sleeps: [Duration] = []
    var suspendAfter = 2

    func now() -> Date {
        nowDate
    }

    func sleep(for duration: Duration) async throws {
        sleeps.append(duration)
        if sleeps.count >= suspendAfter {
            try await Task.sleep(for: .seconds(30))
        }
    }
}
