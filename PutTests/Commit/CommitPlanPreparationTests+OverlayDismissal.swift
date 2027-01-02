import AppKit
import Foundation
import Testing

@testable import Put

extension CommitPlanPreparationTests {
	@Test func overlayDismissalDuringPlanPreparationPreventsWriteAndPost()
		async throws
	{
		let planner = GatedCommitPlanner()
		let harness = try DirectPasteHarness(planner: planner)
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let controller = OverlayController(
			store: OverlayStore(loader: LocalRegisterLoader()),
			menuController: AppMenuController(),
			commitExecutor: harness.commitExecutor,
			directPaste: harness.coordinator,
			frontmostTarget: { PreviousAppTarget(harness.previousApp) }
		)
		defer { controller.dismiss() }
		let register = try DirectPasteFixture.register()

		controller.present()
		let task = try #require(controller.commit(register))
		await planner.waitForRequest(0)
		controller.dismiss()
		#expect(task.isCancelled)

		planner.finish(
			0,
			with: copiedPlan(for: register, snapshot: .plainText("Clip"))
		)
		await task.value

		#expect(harness.pasteboard.writtenSnapshots.isEmpty)
		#expect(harness.accessibility.isTrustedCalls == 0)
		#expect(harness.previousApp.activateCalls == 0)
		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)
		#expect(!harness.dismissed)
		#expect(!controller.store.isPresented)

		controller.present()
		let latestTask = try #require(controller.commit(register))
		await planner.waitForRequest(1)
		planner.finish(
			1,
			with: copiedPlan(for: register, snapshot: .plainText("Clip"))
		)
		await latestTask.value

		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
		#expect(harness.poster.postCount == 1)
		#expect(harness.presenter.specs.isEmpty)
		#expect(!controller.isOpen)
		#expect(!controller.store.isPresented)
	}
}
