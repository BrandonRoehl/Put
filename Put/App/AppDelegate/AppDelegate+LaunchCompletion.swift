import AppKit
import Foundation

extension AppDelegate {
	func completeLaunchComposition(
		store: SwiftDataPutStore,
		services: PutAppServices,
		launchReason: LaunchReason,
		monitor: ClipboardMonitor,
		commitExecutor: CommitExecutor,
		accessController: PasteboardAccessController,
		screenSharingVisibility: ScreenSharingVisibilityController,
		rulesModel: CaptureRulesModel,
		directPaste: DirectPasteCoordinator,
		overlayStore: OverlayStore,
		menuController: AppMenuController
	) {
		let syncModel = Self.makeSyncModel(store: store) { [weak self] in
			self?.overlayStore?.reloadRegisters()
			self?.generalSettingsModel?.refreshFromStore()
		}
		self.syncSettingsModel = syncModel
		overlayStore.onStoreMutated = {
			services.refreshSyncProjection()
		}
		monitor.onOutcome = { [weak overlayStore] outcome in
			switch outcome {
			case .captured, .coalesced:
				overlayStore?.reloadRegisters(preservingPreview: true)
				services.refreshSyncProjection()
			default:
				break
			}
		}

		let hotKeyCenter = GlobalHotKeyCenter()
		self.hotKeyCenter = hotKeyCenter
		let overlayController = OverlayController(
			store: overlayStore,
			menuController: menuController,
			commitExecutor: commitExecutor,
			directPaste: directPaste,
			accessController: accessController,
			screenSharingVisibility: screenSharingVisibility,
			plainTextModifier: (try? store.plainTextModifier()) ?? .shift,
			quickPasteModifier: (try? store.quickPasteModifier()) ?? .command,
			quickPasteRegistrar: hotKeyCenter
		)
		self.overlayController = overlayController
		overlayStore.onCommit = { [weak overlayController] register in
			overlayController?.commit(register, canCommitValidated: true)
		}

		let statusItemController = StatusItemController(
			menuController: menuController,
			isVisible: (try? store.showMenuBarIcon())
				?? GeneralSettingDefaults.showMenuBarIcon
		) { [weak overlayController] in
			overlayController?.handleStatusItemClick()
		}
		self.statusItemController = statusItemController

		let settingsModel = GeneralSettingsModel(
			store: store,
			launchAtLoginService: SystemLaunchAtLoginService(),
			directPasteCoordinator: directPaste,
			accessController: accessController,
			onAlwaysPastePlainTextChange: { [weak overlayStore] enabled in
				overlayStore?.alwaysPastePlainText = enabled
			},
			onMenuBarVisibilityChange: { [weak statusItemController] visible in
				statusItemController?.setVisible(visible)
			},
			onScreenSharingVisibilityChange: { visible in
				screenSharingVisibility.isVisibleInCapture = visible
			},
			onDataChange: {
				services.notifyStoreMutated()
			}
		)
		self.generalSettingsModel = settingsModel
		let shortcutsModel = ShortcutsSettingsModel(
			store: store,
			registrar: hotKeyCenter,
			onHotKeyAction: { [weak overlayController] action in
				switch action {
				case .activatePut:
					overlayController?.toggle()
				case .showNextRegisterBin:
					overlayController?.showNextRegisterBin()
				case .showPreviousRegisterBin:
					overlayController?.showPreviousRegisterBin()
				}
			},
			onQuickPasteModifierChange: { [weak overlayController] modifier in
				overlayController?.quickPasteModifier = modifier
			},
			onPlainTextModifierChange: { [weak overlayController] modifier in
				overlayController?.plainTextModifier = modifier
			}
		)
		self.shortcutsSettingsModel = shortcutsModel
		services.configureRefreshHooks(
			reloadOverlay: { [weak overlayStore] in
				overlayStore?.reloadRegisters()
			},
			refreshSync: { [weak syncModel] in
				syncModel?.requestRefresh()
			},
			presentOverlay: { [weak overlayController] in
				overlayController?.present()
			}
		)
		let mcpModel = MCPSettingsModel(
			store: store,
			access: services.access,
			now: services.now,
			onStoreMutated: {
				services.notifyStoreMutated()
			}
		)
		self.mcpSettingsModel = mcpModel
		#if PUT_SPARKLE_SUPPORTED
			if let updateController = self.updateController {
				settingsSceneModel.content = SettingsSceneContent(
					generalModel: settingsModel,
					shortcutsModel: shortcutsModel,
					rulesModel: rulesModel,
					syncModel: syncModel,
					mcpModel: mcpModel,
					updateController: updateController
				)
			}
		#else
			settingsSceneModel.content = SettingsSceneContent(
				generalModel: settingsModel,
				shortcutsModel: shortcutsModel,
				rulesModel: rulesModel,
				syncModel: syncModel,
				mcpModel: mcpModel
			)
		#endif

		accessController.start()
		monitor.start()
		#if PUT_SPARKLE_SUPPORTED
			self.updateController?.start()
			if launchReason == .manual {
				self.updateController?.handleInteractiveUse()
			}
		#endif

		if launchReason == .manual {
			overlayController.present(preferClipboardHistory: true)
		}
		Task { [weak syncModel] in
			await syncModel?.restoreIfNeeded()
		}
		Task { [weak mcpModel] in
			await mcpModel?.restoreIfNeeded()
		}
	}
}
