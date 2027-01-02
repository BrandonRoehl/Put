import AppKit
import Carbon
import Foundation
import Testing

@testable import Put

extension QuickPasteTests {
	@Test func quickPasteRegistrationLifecycleFollowsOpenStateAndModifier() {
		let registrar = FakeHotKeyRegistrar()
		var firedSlots: [Int] = []
		let manager = QuickPasteHotKeyManager(registrar: registrar) {
			firedSlots.append($0)
		}

		manager.modifierDidChange(to: .shift, isOpen: false)
		#expect(registrar.registrations.isEmpty)
		#expect(registrar.unregisteredIDs.isEmpty)

		manager.overlayDidOpen(modifier: .command)
		#expect(registrar.registrations.count == 9)
		let commandIDs = registrar.registrations.map(\.id)
		#expect(Set(commandIDs).count == 9)
		#expect(commandIDs.allSatisfy { ![1, 2, 3].contains($0) })
		let expectedKeys: [UInt32] = [
			UInt32(kVK_ANSI_1), UInt32(kVK_ANSI_2), UInt32(kVK_ANSI_3),
			UInt32(kVK_ANSI_4), UInt32(kVK_ANSI_5), UInt32(kVK_ANSI_6),
			UInt32(kVK_ANSI_7), UInt32(kVK_ANSI_8), UInt32(kVK_ANSI_9),
		]
		#expect(registrar.registrations.map(\.binding.keyCode) == expectedKeys)
		#expect(
			registrar.registrations.allSatisfy {
				$0.binding.modifiers == UInt32(cmdKey)
			}
		)
		registrar.fire(id: GlobalHotKeyID.quickPaste(slot: 5))
		#expect(firedSlots == [5])

		manager.update(isOpen: true, modifier: .command)
		#expect(registrar.registrations.count == 9)

		manager.modifierDidChange(to: .shift, isOpen: true)
		#expect(registrar.unregisteredIDs.count == 9)
		#expect(registrar.registrations.count == 18)
		let shiftRegistrations = Array(registrar.registrations.suffix(9))
		#expect(Set(shiftRegistrations.map(\.id)) == Set(commandIDs))
		#expect(
			shiftRegistrations.allSatisfy {
				$0.binding.modifiers == UInt32(shiftKey)
			}
		)

		manager.overlayDidClose()
		#expect(registrar.unregisteredIDs.count == 18)
		manager.modifierDidChange(to: .option, isOpen: false)
		#expect(registrar.registrations.count == 18)
		#expect(registrar.unregisteredIDs.count == 18)
	}

	@Test func controllerModifierChangeWhileClosedDoesNotRegister() {
		let registrar = FakeHotKeyRegistrar()
		let overlay = OverlayStore(loader: LocalRegisterLoader())
		let controller = makeController(
			store: overlay,
			flags: { [] },
			pasteboard: FakePasteboard(),
			registrar: registrar
		)
		controller.quickPasteModifier = .option
		#expect(registrar.registrations.isEmpty)
		#expect(registrar.unregisteredIDs.isEmpty)
		#expect(overlay.quickPasteModifier == .option)
	}
}
