import AppKit
import Foundation

#if DEBUG
	extension AppDelegate {
		func launchUITestOverlay() {
			SettingsDefaults.resetUITestSuite()
			let services = PutAppServices.shared
			do {
				try services.prepare()
				try services.store.createRegisterBin(
					name: "UI Test Bin",
					color: .red,
					at: Date()
				)
				if ProcessInfo.processInfo.arguments.contains(
					"--ui-testing-overflow"
				) {
					for index in 0..<32 {
						try services.store.createRegisterBin(
							name: "Overflow Register Bin \(index)",
							color: .red,
							at: Date()
						)
					}
				}
				if ProcessInfo.processInfo.arguments.contains(
					"--ui-testing-long-preview"
				) {
					let date = Date(timeIntervalSince1970: 100)
					let text =
						String(repeating: "ordinary line\n", count: 10_000)
						+ "late match marker"
					try services.store.saveRegister(
						RegisterSnapshot(
							id: UUID(),
							registerBinID: RegisterBinIdentifiers
								.clipboardHistory,
							kind: .text,
							text: text,
							sourceAppName: "Long Preview",
							snapshotPayload: try JSONEncoder().encode(
								PasteboardSnapshot.plainText(text)
							),
							captureTime: date,
							entryTime: date,
							updatedAt: date
						)
					)
				}
				if ProcessInfo.processInfo.arguments.contains(
					"--ui-testing-drag"
				) {
					let fixtures: [(name: String, time: TimeInterval)] = [
						("Drag Alpha", 100),
						("Drag Beta", 101),
						("Other Gamma", 99),
					]
					for fixture in fixtures {
						let date = Date(
							timeIntervalSince1970: fixture.time
						)
						let text = "UI test content \(fixture.name)"
						try services.store.saveRegister(
							RegisterSnapshot(
								id: UUID(),
								registerBinID: RegisterBinIdentifiers
									.clipboardHistory,
								kind: .text,
								text: text,
								sourceAppName: fixture.name,
								snapshotPayload: try JSONEncoder().encode(
									PasteboardSnapshot.plainText(text)
								),
								captureTime: date,
								entryTime: date,
								updatedAt: date
							)
						)
					}
				}
			} catch {
				fatalError("Could not prepare UI test store: \(error)")
			}
			let store = services.store
			let overlayStore = OverlayStore(
				store: store,
				loader: SwiftDataRegisterLoader(container: store.container)
			)
			settingsSceneModel.content = SettingsPreview.sceneContent()
			let menuController = AppMenuController { [weak self] in
				self?.showSettings()
			}
			let hotKeys = GlobalHotKeyCenter()
			hotKeyCenter = hotKeys
			let toastController = ToastController()
			let executor = CommitExecutor(
				pasteboard: SystemPasteboardAdapter(),
				toastPresenter: toastController,
				recordOwnWrite: { _ in }
			)
			let controller = OverlayController(
				store: overlayStore,
				menuController: menuController,
				commitExecutor: executor,
				quickPasteRegistrar: hotKeys
			)
			if ProcessInfo.processInfo.arguments.contains(
				"--ui-testing-activate"
			) {
				hotKeys.register(
					binding: .activatePutDefault,
					id: GlobalHotKeyID.activatePut
				) {
					[weak controller] in controller?.toggle()
				}
			}
			self.overlayStore = overlayStore
			self.menuController = menuController
			self.toastController = toastController
			self.overlayController = controller
			controller.present(preferClipboardHistory: true)
		}
	}
#endif
