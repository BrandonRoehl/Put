import Foundation

@testable import Put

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
		preparation: any RegisterCapturePreparing = RegisterCapturePreparer(),
		persistencePreparation: any RegisterPersistencePreparing =
			RegisterPersistencePreparer()
	) throws {
		store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: CaptureTestSupport.baseTime)
		)
		pasteboard = FakePasteboard()
		clock = FakeClipboardClock()
		sourceApps = FakeFrontmostAppProvider()
		sourceApps.app = CaptureTestSupport.safari
		secureInput = FakeSecureInputProvider()
		bookmarks = FakeBookmarkProvider()
		let root = FileManager.default.temporaryDirectory
			.appendingPathComponent(
				"PutManagedCapture-\(UUID().uuidString)",
				isDirectory: true
			)
		managedStore = ManagedFileStore(rootURL: root)
		fileReferences = LocalFileReferenceService(
			bookmarks: bookmarks,
			managed: managedStore
		)
		modeBox = StorageModeBox(storageMode)
		processor = RegisterCaptureProcessor(
			store: store,
			rules: rules,
			secureInput: secureInput,
			byteCap: byteCap,
			fileReferences: fileReferences,
			storageModeProvider: { [modeBox] in modeBox.mode },
			preparation: preparation,
			persistencePreparation: persistencePreparation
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
