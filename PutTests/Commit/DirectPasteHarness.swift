import Foundation
import Testing

@testable import Put

final class DirectPasteHarness {
	let store: SwiftDataPutStore
	let pasteboard: FakePasteboard
	let presenter: FakeToastPresenter
	let accessibility: FakeAccessibilityTrustProvider
	let poster: FakePasteKeystrokePoster
	let clock: FakePasteClock
	let ownWrites: OwnWriteRecorder
	let openSettingsCalls: ActionRecorder
	let previousApp: FakePreviousApp
	let commitExecutor: CommitExecutor
	let coordinator: DirectPasteCoordinator
	var dismissed = false

	init(
		isSupported: Bool = true,
		store: SwiftDataPutStore? = nil,
		planner: (any CommitPlanning)? = nil,
		activationWaiter: (any DirectPasteActivationWaiting)? = nil,
		imageExporter: (any ImageFileExporting)? = nil,
		imageExportMaintenance: (any ImageExportMaintaining)? = nil
	) throws {
		let store = try store ?? StorageFixtures.makeStore()
		let pasteboard = FakePasteboard()
		let presenter = FakeToastPresenter()
		let accessibility = FakeAccessibilityTrustProvider()
		let poster = FakePasteKeystrokePoster()
		let clock = FakePasteClock()
		let ownWrites = OwnWriteRecorder()
		let openSettingsCalls = ActionRecorder()
		self.store = store
		self.pasteboard = pasteboard
		self.presenter = presenter
		self.accessibility = accessibility
		self.poster = poster
		self.clock = clock
		self.ownWrites = ownWrites
		self.openSettingsCalls = openSettingsCalls
		self.previousApp = FakePreviousApp()
		let executor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: presenter,
			recordOwnWrite: { ownWrites.record($0) },
			imageExportMaintenance: imageExportMaintenance
		)
		self.commitExecutor = executor
		self.coordinator = DirectPasteCoordinator(
			commitExecutor: executor,
			commitPlanner: planner,
			store: store,
			imageExporter: imageExporter,
			isSupported: isSupported,
			accessibility: accessibility,
			pasteKeystroke: poster,
			activationWaiter: activationWaiter,
			clock: clock,
			openSystemSettings: { openSettingsCalls.record() }
		)
	}

	@discardableResult
	func commit(
		_ register: RegisterSnapshot,
		plainTextOnly: Bool = false,
		fileReferences: (any CommitFileResolving)? = nil,
		backgroundCapturePaused: Bool = false,
		previousApp: FakePreviousApp? = nil
	) -> Task<Void, Never> {
		let target = previousApp ?? self.previousApp
		return coordinator.commit(
			register,
			plainTextOnly: plainTextOnly,
			fileReferences: fileReferences,
			previousApp: PreviousAppTarget(target),
			beforeCompletion: { [weak self] in self?.dismissed = true },
			backgroundCapturePaused: backgroundCapturePaused
		)
	}
}
