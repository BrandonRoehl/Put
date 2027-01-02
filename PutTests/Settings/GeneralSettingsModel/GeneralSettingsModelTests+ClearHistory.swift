import AppKit
import Foundation
import Testing

@testable import Put

extension GeneralSettingsModelTests {
	@Test
	func clearClipboardHistoryConfirmCopyDeletesOnlyHistoryAndRefreshesOverlay()
		async throws
	{
		#expect(
			ClearClipboardHistoryCopy.message.contains(
				"this device's Clipboard History"
			)
		)
		#expect(
			ClearClipboardHistoryCopy.message.contains(
				"Custom Bins are untouched"
			)
		)
		let store = try StorageFixtures.makeStore()
		try store.saveRegisterBin(
			.clipboardHistory(updatedAt: GeneralSettingsFixtures.base)
		)
		let custom = try store.createRegisterBin(
			name: "Keep",
			color: .green,
			at: GeneralSettingsFixtures.base
		)
		for index in 0..<3 {
			_ = try GeneralSettingsFixtures.saveText(
				"history \(index)",
				on: RegisterBinIdentifiers.clipboardHistory,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		for index in 0..<2 {
			_ = try GeneralSettingsFixtures.saveText(
				"custom \(index)",
				on: custom.id,
				at: GeneralSettingsFixtures.base.addingTimeInterval(
					Double(index)
				),
				in: store
			)
		}
		let overlay = OverlayStore(
			store: store,
			loader: SwiftDataRegisterLoader(container: store.container)
		)
		await overlay.presentForTesting()
		overlay.selectNext()
		#expect(overlay.selectedRegister != nil)
		let model = GeneralSettingsFixtures.makeModel(
			store: store,
			onDataChange: { overlay.reloadRegisters() }
		)

		#expect(model.clearClipboardHistory() == 3)
		await overlay.loadVisibleRegistersForTesting()
		#expect(try store.clipboardHistoryRegisters().isEmpty)
		#expect(
			try store.registers(onRegisterBin: custom.id).map(\.text) == [
				"custom 1", "custom 0",
			]
		)
		#expect(
			overlay.activeRegisterBinID
				== RegisterBinIdentifiers.clipboardHistory
		)
		#expect(overlay.registers.isEmpty)
		#expect(overlay.selectedRegisterID == nil)
		#expect(overlay.emptyState == .clipboardHistory)
		#expect(model.clearClipboardHistory() == 0)

		_ = try GeneralSettingsFixtures.saveText(
			"history again",
			on: RegisterBinIdentifiers.clipboardHistory,
			at: GeneralSettingsFixtures.base.addingTimeInterval(20),
			in: store
		)
		await overlay.presentForTesting()
		overlay.selectRegisterBin(id: custom.id)
		await overlay.loadVisibleRegistersForTesting()
		#expect(model.clearClipboardHistory() == 1)
		await overlay.loadVisibleRegistersForTesting()
		#expect(overlay.activeRegisterBinID == custom.id)
		#expect(overlay.registers.map(\.text) == ["custom 1", "custom 0"])
		#expect(try store.clipboardHistoryRegisters().isEmpty)
	}
}
