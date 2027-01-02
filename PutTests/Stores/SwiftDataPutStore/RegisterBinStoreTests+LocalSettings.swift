import Carbon
import Foundation
import Testing

@testable import Put

extension RegisterBinStoreTests {
	@Test func lastViewedRegisterBinAndHotKeyBindingsAreDeviceLocal() throws {
		let store = try makeStoreWithHistory()
		let base = CaptureTestSupport.baseTime
		let custom = try store.createRegisterBin(
			name: "Custom",
			color: .blue,
			at: base
		)
		#expect(try store.lastViewedRegisterBinID() == nil)

		let projectionBefore = try store.projectionSnapshot()
		try store.setLastViewedRegisterBinID(custom.id)
		#expect(try store.lastViewedRegisterBinID() == custom.id)
		#expect(try store.projectionSnapshot() == projectionBefore)

		let remoteBoard = RegisterBinSnapshot(
			id: UUID(),
			name: "Remote",
			colorName: RegisterBinPalette.red.rawValue,
			orderIndex: 2,
			updatedAt: base
		)
		try store.applyRemote(
			ProjectionSnapshot(
				registerBins: [.clipboardHistory(), remoteBoard],
				registers: [],
				historyCapacity: 100,
				historyCapacityUpdatedAt: base
			)
		)
		#expect(try store.lastViewedRegisterBinID() == custom.id)
		#expect(try store.historyCapacity() == 100)

		#expect(HotKeyAction.activatePut.defaultBinding == .activatePutDefault)
		#expect(
			HotKeyAction.showNextRegisterBin.defaultBinding
				== .showNextRegisterBinDefault
		)
		#expect(
			HotKeyAction.showPreviousRegisterBin.defaultBinding
				== .showPreviousRegisterBinDefault
		)
		#expect(HotKeyBinding.showNextRegisterBinDefault.displayString == "⌘]")
		#expect(
			HotKeyBinding.showPreviousRegisterBinDefault.displayString == "⌘["
		)
		#expect(
			HotKeyBinding.showNextRegisterBinDefault.keyCode
				== UInt32(kVK_ANSI_RightBracket)
		)
		#expect(
			HotKeyBinding.showPreviousRegisterBinDefault.keyCode
				== UInt32(kVK_ANSI_LeftBracket)
		)

		#expect(
			try store.hotKeyBinding(for: .activatePut) == .activatePutDefault
		)
		#expect(
			try store.hotKeyBinding(for: .showNextRegisterBin)
				== .showNextRegisterBinDefault
		)
		let customBinding = HotKeyBinding(
			keyCode: UInt32(kVK_ANSI_N),
			modifiers: UInt32(cmdKey | optionKey)
		)
		try store.setHotKeyBinding(customBinding, for: .showNextRegisterBin)
		#expect(
			try store.hotKeyBinding(for: .showNextRegisterBin) == customBinding
		)
		#expect(
			try store.setting(
				forKey: HotKeyAction.showNextRegisterBin.settingKey
			)
				== customBinding.settingValue
		)
		try store.setHotKeyBinding(nil, for: .showNextRegisterBin)
		#expect(try store.hotKeyBinding(for: .showNextRegisterBin) == nil)
	}
}
