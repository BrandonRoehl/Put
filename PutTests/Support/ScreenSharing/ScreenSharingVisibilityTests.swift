import AppKit
import Foundation
import Testing

@testable import Put

struct ScreenSharingVisibilityTests {
    @Test func sharedRuleMapsVisibilityToSharingType() {
        #expect(ScreenSharingCaptureRule.sharingType(visibleInCapture: true) == .readOnly)
        #expect(ScreenSharingCaptureRule.sharingType(visibleInCapture: false) == .none)
    }

    @Test func controllerUpdatesExistingWindowsAndAppliesToNewWindows() {
        let controller = ScreenSharingVisibilityController(isVisibleInCapture: true)
        let first = CaptureVisibilityPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        controller.register(first)
        #expect(first.sharingType == .readOnly)
        #expect(controller.isVisibleInCapture)

        controller.isVisibleInCapture = false
        #expect(first.sharingType == .none)

        let second = CaptureVisibilityPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        controller.register(second)
        #expect(second.sharingType == .none)

        controller.isVisibleInCapture = true
        #expect(first.sharingType == .readOnly)
        #expect(second.sharingType == .readOnly)
    }

    @Test func overlayWindowFollowsSettingForExistingAndNewPanels() {
        let visibility = ScreenSharingVisibilityController(isVisibleInCapture: true)
        let executor = CommitExecutor(
            pasteboard: FakePasteboard(),
            toastPresenter: FakeToastPresenter(),
            recordOwnWrite: { _ in }
        )
        let controller = OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: executor,
            screenSharingVisibility: visibility
        )
        defer { controller.dismiss() }

        controller.toggle()
        #expect(controller.panel?.sharingType == .readOnly)

        visibility.isVisibleInCapture = false
        #expect(controller.panel?.sharingType == NSWindow.SharingType.none)
        #expect(controller.isOpen)

        visibility.isVisibleInCapture = true
        #expect(controller.panel?.sharingType == .readOnly)

        controller.dismiss()
        visibility.isVisibleInCapture = false
        let later = OverlayController(
            store: OverlayStore(loader: LocalRegisterLoader()),
            menuController: AppMenuController(),
            commitExecutor: executor,
            screenSharingVisibility: visibility
        )
        defer { later.dismiss() }
        later.toggle()
        #expect(later.panel?.sharingType == NSWindow.SharingType.none)
    }

    @Test func toastWindowFollowsSettingForExistingAndNewPanels() {
        let visibility = ScreenSharingVisibilityController(isVisibleInCapture: true)
        let controller = ToastController(screenSharingVisibility: visibility)
        controller.show(.notice(message: "Notice"))
        #expect(controller.panel?.sharingType == .readOnly)

        visibility.isVisibleInCapture = false
        #expect(controller.panel?.sharingType == NSWindow.SharingType.none)

        visibility.isVisibleInCapture = true
        #expect(controller.panel?.sharingType == .readOnly)

        visibility.isVisibleInCapture = false
        let later = ToastController(screenSharingVisibility: visibility)
        later.show(.notice(message: "Later notice"))
        #expect(later.panel?.sharingType == NSWindow.SharingType.none)
    }

    @Test func settingsChangePersistsAndUpdatesSharedVisibilityImmediately() throws {
        let store = try StorageFixtures.makeStore()
        let visibility = ScreenSharingVisibilityController(
            isVisibleInCapture: (try? store.showPutDuringScreenSharing())
                ?? GeneralSettingDefaults.showPutDuringScreenSharing
        )
        let model = GeneralSettingsFixtures.makeModel(
            store: store,
            onScreenSharingVisibilityChange: { visibility.isVisibleInCapture = $0 }
        )
        let window = CaptureVisibilityPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        visibility.register(window)
        #expect(model.showPutDuringScreenSharing)
        #expect(window.sharingType == .readOnly)

        model.setShowPutDuringScreenSharing(false)
        #expect(!model.showPutDuringScreenSharing)
        #expect(try !store.showPutDuringScreenSharing())
        #expect(!visibility.isVisibleInCapture)
        #expect(window.sharingType == .none)

        let reloaded = GeneralSettingsFixtures.makeModel(
            store: store,
            onScreenSharingVisibilityChange: { visibility.isVisibleInCapture = $0 }
        )
        #expect(!reloaded.showPutDuringScreenSharing)

        model.setShowPutDuringScreenSharing(true)
        #expect(try store.showPutDuringScreenSharing())
        #expect(window.sharingType == .readOnly)
    }
}
