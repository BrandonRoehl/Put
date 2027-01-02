import AppKit
import Foundation
import Testing

@testable import Put

final class FakePreviousAppTargetQueue {
	private var apps: [FakePreviousApp]

	init(_ apps: [FakePreviousApp]) {
		self.apps = apps
	}

	func next() -> PreviousAppTarget {
		PreviousAppTarget(apps.removeFirst())
	}
}

struct OverlayControllerDirectPasteTests {
	func makeController(
		harness: DirectPasteHarness,
		targets: FakePreviousAppTargetQueue,
		store: OverlayStore = OverlayStore(loader: LocalRegisterLoader())
	) -> OverlayController {
		OverlayController(
			store: store,
			menuController: AppMenuController(),
			commitExecutor: harness.commitExecutor,
			directPaste: harness.coordinator,
			frontmostTarget: { targets.next() }
		)
	}
	@Test(arguments: [true, false])
	func commitUsesCurrentDestinationOrCopiesWhenNoneExists(hasTarget: Bool)
		async throws
	{
		let harness = try DirectPasteHarness()
		harness.accessibility.trusted = true
		harness.previousApp.frontmost = true
		let original = FakePreviousApp()
		var current: PreviousAppTarget? = PreviousAppTarget(original)
		let controller = OverlayController(
			store: OverlayStore(loader: LocalRegisterLoader()),
			menuController: AppMenuController(),
			commitExecutor: harness.commitExecutor,
			directPaste: harness.coordinator,
			frontmostTarget: { current }
		)
		controller.present()
		defer { controller.dismiss() }
		current = hasTarget ? PreviousAppTarget(harness.previousApp) : nil
		let register = try DirectPasteFixture.register()
		let task = try #require(controller.commit(register))
		await task.value

		#expect(original.activateCalls == 0)
		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
		#expect(harness.previousApp.activateCalls == (hasTarget ? 1 : 0))
		#expect(harness.poster.postCount == (hasTarget ? 1 : 0))
		if !hasTarget { #expect(harness.presenter.specs == [.copyOnly]) }
	}

	@Test func dismissDuringActivationWaitPreventsPasteAndTimeoutToast()
		async throws
	{
		let waiter = GatedDirectPasteActivationWaiter()
		let harness = try DirectPasteHarness(activationWaiter: waiter)
		harness.accessibility.trusted = true
		let controller = makeController(
			harness: harness,
			targets: FakePreviousAppTargetQueue([harness.previousApp])
		)
		defer { controller.dismiss() }
		let register = try DirectPasteFixture.register()

		controller.present()
		await controller.store.waitForPendingSummaryLoad()
		let task = try #require(controller.commit(register))
		await waiter.waitForRequest()
		#expect(!controller.isOpen)
		#expect(!controller.store.isPresented)

		controller.dismiss()
		#expect(task.isCancelled)
		waiter.finish(becameFrontmost: false)
		await task.value

		#expect(harness.poster.postCount == 0)
		#expect(harness.presenter.specs.isEmpty)
		#expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
		#expect(harness.previousApp.activateCalls == 1)
	}
}
