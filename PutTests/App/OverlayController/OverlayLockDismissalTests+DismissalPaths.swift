import AppKit
import Foundation
import Testing

@testable import Put

extension OverlayLockDismissalTests {
	@Test(arguments: [
		RegisterBinUnlockOutcome.cancelled, .failed("Denied"),
		.unavailable("Unavailable"),
	])
	func promptClickKeepsOverlayOpenAndBinLocked(
		outcome: RegisterBinUnlockOutcome
	) async throws {
		let provider = FakeRegisterBinUnlockProvider()
		let (_, overlay, controller, boardID) = try makeFixture(
			provider: provider
		)
		defer { controller.dismiss() }
		controller.present()
		overlay.selectRegisterBin(id: boardID)
		await provider.waitForRequest()

		controller.handleOutsideMouseDown(mouseDown())
		#expect(controller.isOpen)
		provider.respond(outcome)
		await overlay.waitForPendingUnlock()
		#expect(controller.isOpen)
		#expect(overlay.activeRegisterBinID == historyID)
		#expect(!overlay.isRegisterBinAccessible(boardID))

		controller.handleOutsideMouseDown(mouseDown())
		#expect(!controller.isOpen)
	}

	@Test
	func explicitDismissalDuringAuthenticationRestoresOutsideDismissalOnReopen()
		async throws
	{
		let provider = FakeRegisterBinUnlockProvider()
		provider.ignoresCancellation = true
		let (_, overlay, controller, boardID) = try makeFixture(
			provider: provider
		)
		defer { controller.dismiss() }
		controller.present()
		overlay.selectRegisterBin(id: boardID)
		await provider.waitForRequest()

		controller.handleEscape()
		#expect(!controller.isOpen)
		controller.present()
		controller.handleOutsideMouseDown(mouseDown())
		#expect(!controller.isOpen)

		provider.respond(.unlocked)
		await overlay.waitForPendingUnlock()
		#expect(!overlay.isRegisterBinAccessible(boardID))
	}

	@Test func everyOverlayDismissalPathClearsSessionUnlocksAndRelocks()
		async throws
	{
		for path in DismissalPath.allCases {
			let provider = FakeRegisterBinUnlockProvider()
			provider.immediateOutcome = .unlocked
			let fixture = try makeFixture(provider: provider)
			let (store, overlay, controller, boardID) = fixture
			defer { controller.dismiss() }

			controller.present()
			await overlay.loadVisibleRegistersForTesting()
			overlay.selectRegisterBin(id: boardID)
			await overlay.waitForPendingUnlock()
			await overlay.loadVisibleRegistersForTesting()

			#expect(overlay.activeRegisterBinID == boardID)
			#expect(overlay.sessionUnlockedRegisterBinIDs == [boardID])
			#expect(overlay.isRegisterBinAccessible(boardID))

			switch path {
			case .markDismissed:
				overlay.markDismissed()
			case .escape:
				controller.handleEscape()
			case .outsideInteraction:
				controller.handleOutsideMouseDown(mouseDown())
			case .commit:
				let register = try #require(overlay.selectedRegister)
				#expect(controller.commit(register) != nil)
				await controller.waitForPendingCommit()
			}

			if path == .markDismissed {
				controller.dismiss()
			} else {
				#expect(!controller.isOpen)
			}
			#expect(!overlay.isPresented)
			#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
			#expect(!overlay.isRegisterBinAccessible(boardID))
			#expect(overlay.lockedRegisterBinIDs == [boardID])
			#expect(try store.lockedRegisterBinIDs() == [boardID])

			// Reopening falls back to Clipboard History and keeps last-viewed intact.
			controller.present()
			await overlay.loadVisibleRegistersForTesting()
			#expect(overlay.activeRegisterBinID == historyID)
			#expect(overlay.sessionUnlockedRegisterBinIDs.isEmpty)
			#expect(!overlay.isRegisterBinAccessible(boardID))
			#expect(try store.lastViewedRegisterBinID() == boardID)
			controller.dismiss()
		}
	}
}
