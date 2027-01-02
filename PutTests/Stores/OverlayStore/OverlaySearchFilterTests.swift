import Foundation
import Testing

@testable import Put

struct OverlaySearchFilterTests {
	let base = CaptureTestSupport.baseTime

	let historyID = RegisterBinIdentifiers.clipboardHistory

	func makeStore() throws -> SwiftDataPutStore {
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(.clipboardHistory(updatedAt: base))
		return store
	}

	func save(
		_ text: String,
		on boardID: UUID,
		time: TimeInterval,
		sourceApp: String? = "Notes",
		in store: SwiftDataPutStore,
		id: UUID = UUID()
	) throws -> RegisterSnapshot {
		let date = base.addingTimeInterval(time)
		let register = RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: .text,
			text: text,
			sourceAppName: sourceApp,
			isSyncEligible: true,
			captureTime: date,
			entryTime: date,
			updatedAt: date
		)
		try store.saveRegister(register)
		return register
	}

	func makeOverlay(
		store: SwiftDataPutStore,
		registerBinAccess: (any RegisterBinAccessProviding)? = nil,
		unlockProvider: (any RegisterBinUnlockProviding)? = nil,
		onCommit: ((RegisterSnapshot) -> Void)? = nil,
		loader: (any RegisterLoading)? = nil,
		now: @escaping @Sendable () -> Date = Date.init,
		calendar: Calendar = .current
	) -> OverlayStore {
		OverlayStore(
			store: store,
			loader: loader
				?? SwiftDataRegisterLoader(container: store.container),
			unlockProvider: unlockProvider,
			registerBinAccess: registerBinAccess,
			onCommit: onCommit,
			now: now,
			calendar: calendar
		)
	}

	func makeController(store: OverlayStore) -> OverlayController {
		let executor = CommitExecutor(
			pasteboard: FakePasteboard(),
			toastPresenter: FakeToastPresenter(),
			recordOwnWrite: { _ in }
		)
		return OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: executor
		)
	}

	func filterCalendar() -> Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
		calendar.locale = Locale(identifier: "en_US_POSIX")
		return calendar
	}

	func localDate(
		_ calendar: Calendar,
		year: Int,
		month: Int,
		day: Int,
		hour: Int = 0
	) -> Date {
		calendar.date(
			from: DateComponents(year: year, month: month, day: day, hour: hour)
		)!
	}

	func saveFiltered(
		_ text: String,
		kind: RegisterKind = .text,
		boardID: UUID,
		bundleID: String? = nil,
		sourceAppName: String? = nil,
		captureTime: Date? = nil,
		entryTime: Date? = nil,
		in store: SwiftDataPutStore,
		id: UUID = UUID()
	) throws -> RegisterSnapshot {
		let register = RegisterSnapshot(
			id: id,
			registerBinID: boardID,
			kind: kind,
			text: text,
			sourceAppBundleID: bundleID,
			sourceAppName: sourceAppName,
			isSyncEligible: kind.supportsSync,
			captureTime: captureTime,
			entryTime: entryTime ?? captureTime,
			updatedAt: entryTime ?? captureTime
		)
		try store.saveRegister(register)
		return register
	}

	@Test func atLeastOneRegisterBinRemainsSelectedAndResetRestoresActive()
		async throws
	{
		let store = try makeStore()
		let boardA = try store.createRegisterBin(
			name: "A",
			color: .red,
			at: base
		)
		let overlay = makeOverlay(store: store)
		await overlay.presentForTesting()
		overlay.toggleSearch()

		overlay.toggleSearchRegisterBin(id: historyID)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		overlay.setSearchRegisterBinSelected(historyID, false)
		#expect(overlay.searchFilters.registerBinIDs == [historyID])

		overlay.toggleSearchRegisterBin(id: boardA.id)
		#expect(overlay.searchFilters.registerBinIDs == [historyID, boardA.id])
		overlay.setSearchRegisterBinSelected(historyID, false)
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id])

		overlay.toggleSearchRegisterBin(id: boardA.id)
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id])
		overlay.setSearchRegisterBinSelected(boardA.id, false)
		#expect(overlay.searchFilters.registerBinIDs == [boardA.id])
		#expect(overlay.selectedSearchRegisterBinCount == 1)

		overlay.resetSearchFilters()
		#expect(overlay.searchFilters.registerBinIDs == [historyID])
		#expect(overlay.selectedSearchRegisterBins.map(\.id) == [historyID])
		#expect(!overlay.hasActiveSearchFilters)
	}
}
