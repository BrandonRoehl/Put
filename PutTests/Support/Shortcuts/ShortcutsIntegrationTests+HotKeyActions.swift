import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension ShortcutsIntegrationTests {
	@Test func controllerTogglesAndCyclesWithReboundBindingsViaFakeRegistrar()
		async throws
	{
		let store = try ShortcutFixtures.makeStore()
		_ = try store.createRegisterBin(
			name: "One",
			color: .blue,
			at: ShortcutFixtures.base
		)
		_ = try store.createRegisterBin(
			name: "Two",
			color: .green,
			at: ShortcutFixtures.base.addingTimeInterval(1)
		)
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		let registrar = FakeShortcutRegistrar()
		let controller = ShortcutFixtures.makeController(
			store: overlay,
			registrar: registrar,
			pasteboard: FakePasteboard()
		)
		defer {
			if controller.isOpen {
				controller.dismiss()
			}
		}
		let model = ShortcutsSettingsModel(
			store: store,
			registrar: registrar,
			onHotKeyAction: { action in
				switch action {
				case .activatePut:
					controller.toggle()
				case .showNextRegisterBin:
					controller.showNextRegisterBin()
				case .showPreviousRegisterBin:
					controller.showPreviousRegisterBin()
				}
			}
		)

		registrar.fire(id: GlobalHotKeyID.activatePut)
		await overlay.waitForPendingSummaryLoad()
		#expect(controller.isOpen)
		registrar.fire(id: GlobalHotKeyID.activatePut)
		#expect(!controller.isOpen)

		model.beginRecording(for: .activatePut)
		model.handleRecordedKey(
			keyCode: UInt16(kVK_ANSI_N),
			modifierFlags: [.command, .option]
		)
		registrar.fire(id: GlobalHotKeyID.activatePut)
		await overlay.waitForPendingSummaryLoad()
		#expect(controller.isOpen)

		let boardIDs = overlay.registerBins.map(\.id)
		#expect(boardIDs.count == 3)
		// Other tests can change the process-wide key window during each await.
		controller.panel?.makeKey()
		registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.activeRegisterBinID == boardIDs[1])
		controller.panel?.makeKey()
		registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.activeRegisterBinID == boardIDs[2])
		controller.panel?.makeKey()
		registrar.fire(id: GlobalHotKeyID.showPreviousRegisterBin)
		await overlay.waitForPendingSummaryLoad()
		#expect(overlay.activeRegisterBinID == boardIDs[1])

		registrar.fire(id: GlobalHotKeyID.activatePut)
		#expect(!controller.isOpen)
		registrar.fire(id: GlobalHotKeyID.showNextRegisterBin)
		await overlay.waitForPendingSummaryLoad()
		#expect(controller.isOpen)
		#expect(overlay.activeRegisterBinID == boardIDs[2])
	}
}
