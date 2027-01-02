import AppKit
import Foundation

extension AppDelegate {
	func applicationDidFinishLaunching(_ notification: Notification) {
		#if DEBUG
			if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
				launchUITestOverlay()
				return
			}
		#endif
		let launchReason = LaunchReason.current()
		let services = PutAppServices.shared
		let store = services.store
		let imageExporter =
			services.imageExporter
			?? LocalImageFileExporter(rootURL: Self.imageExportsRoot())
		do {
			try services.prepare()
		} catch {
			NSLog("Put: failed to prepare Clipboard History: \(error)")
		}
		do {
			imageExporter.sweepOrphanExports(keeping: try store.registerIDs())
		} catch {
			NSLog("Put: failed to sweep image exports: \(error)")
		}

		#if PUT_SPARKLE_SUPPORTED
			let updateController = UpdateComposition.makeController()
			self.updateController = updateController
			let menuController = AppMenuController(
				updateController: updateController
			) {
				[weak self] in
				self?.showSettings()
			}
		#else
			let menuController = AppMenuController { [weak self] in
				self?.showSettings()
			}
		#endif
		self.menuController = menuController

		let pasteboard = SystemPasteboardAdapter()
		let clock = SystemClipboardClock()
		let fileReferences = LocalFileReferenceService(
			bookmarks: SystemSecurityScopedBookmarkProvider(),
			managed: ManagedFileStore(rootURL: Self.managedFilesRoot())
		)
		let processor = RegisterCaptureProcessor(
			store: store,
			rules: .standard,
			secureInput: SystemSecureInputProvider(),
			fileReferences: fileReferences,
			storageModeProvider: {
				(try? store.fileStorageMode()) ?? .reference
			}
		)
		let rulesModel = CaptureRulesModel(
			store: store,
			onRulesChange: { [weak processor] rules in
				processor?.rules = rules
			}
		)
		processor.rules = rulesModel.captureRules
		self.captureRulesModel = rulesModel
		let accessProvider = SystemPasteboardAccessProvider()
		let accessController = PasteboardAccessController(
			provider: accessProvider,
			clock: clock
		)
		self.pasteboardAccessController = accessController

		let monitor = ClipboardMonitor(
			pasteboard: pasteboard,
			clock: clock,
			sourceAppProvider: WorkspaceFrontmostAppProvider(),
			processor: processor,
			accessProvider: accessProvider
		)
		self.clipboardMonitor = monitor

		let screenSharingVisibility = ScreenSharingVisibilityController(
			isVisibleInCapture: (try? store.showPutDuringScreenSharing())
				?? GeneralSettingDefaults.showPutDuringScreenSharing
		)
		let toastController = ToastController(
			screenSharingVisibility: screenSharingVisibility
		)
		self.toastController = toastController
		monitor.onNotice = { [weak toastController] spec in
			toastController?.show(spec)
		}

		let commitExecutor = CommitExecutor(
			pasteboard: pasteboard,
			toastPresenter: toastController,
			recordOwnWrite: { [weak monitor] changeCount in
				monitor?.recordOwnWrite(changeCount: changeCount)
			},
			soundPlayer: GatedCommitSoundPlayer(store: store),
			imageExportMaintenance: imageExporter
		)

		let directPaste = DirectPasteCoordinator(
			commitExecutor: commitExecutor,
			store: store,
			imageExporter: imageExporter,
			isSupported: DirectPasteSupport.isSupported,
			accessibility: SystemAccessibilityTrustProvider(),
			pasteKeystroke: SystemPasteKeystrokePoster(),
			clock: clock
		)
		self.directPaste = directPaste

		let registerLoader = SwiftDataRegisterLoader(
			container: store.container,
			fileReferences: fileReferences,
			search: store.search
		)
		let overlayStore = OverlayStore(
			store: store,
			fileReferences: fileReferences,
			loader: registerLoader,
			imageExporter: imageExporter
		)
		overlayStore.onNotice = { [weak toastController] spec in
			toastController?.show(spec)
		}
		overlayStore.alwaysPastePlainText =
			(try? store.alwaysPastePlainText())
			?? GeneralSettingDefaults.alwaysPastePlainText
		self.overlayStore = overlayStore

		#if PUT_SPARKLE_SUPPORTED
			let configureSettingsScene: SettingsSceneConfigurer = {
				[settingsSceneModel]
				generalModel,
				shortcutsModel,
				rulesModel,
				syncModel,
				mcpModel in
				settingsSceneModel.content = SettingsSceneContent(
					generalModel: generalModel,
					shortcutsModel: shortcutsModel,
					rulesModel: rulesModel,
					syncModel: syncModel,
					mcpModel: mcpModel,
					updateController: updateController
				)
			}
		#else
			let configureSettingsScene: SettingsSceneConfigurer = {
				[settingsSceneModel]
				generalModel,
				shortcutsModel,
				rulesModel,
				syncModel,
				mcpModel in
				settingsSceneModel.content = SettingsSceneContent(
					generalModel: generalModel,
					shortcutsModel: shortcutsModel,
					rulesModel: rulesModel,
					syncModel: syncModel,
					mcpModel: mcpModel
				)
			}
		#endif
		completeLaunchComposition(
			store: store,
			services: services,
			launchReason: launchReason,
			monitor: monitor,
			pasteboard: pasteboard,
			commitExecutor: commitExecutor,
			accessController: accessController,
			screenSharingVisibility: screenSharingVisibility,
			rulesModel: rulesModel,
			directPaste: directPaste,
			overlayStore: overlayStore,
			menuController: menuController,
			configureSettingsScene: configureSettingsScene
		)
	}
}
