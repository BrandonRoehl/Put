import Foundation
import Testing

@testable import Put

struct DirectPastePlanningTests {
    @Test func plannerChoosesDirectPasteOnlyWhenAvailable() async throws {
        let register = try DirectPasteFixture.register()
        let availabilityCases: [(DirectPasteAvailability, CommitAction)] = [
            (
                DirectPasteAvailability(
                    isSupported: true, isEnabled: true, isAccessibilityGranted: true
                ),
                .directPaste
            ),
            (
                DirectPasteAvailability(
                    isSupported: true, isEnabled: true, isAccessibilityGranted: false
                ),
                .copyOnly(.copyOnly)
            ),
            (
                DirectPasteAvailability(
                    isSupported: true, isEnabled: false, isAccessibilityGranted: true
                ),
                .copyOnly(.copyOnly)
            ),
            (
                DirectPasteAvailability(
                    isSupported: false, isEnabled: true, isAccessibilityGranted: true
                ),
                .copyOnly(.copyOnly)
            ),
            (DirectPasteAvailability.unavailable, .copyOnly(.copyOnly)),
        ]

        for (availability, expectedAction) in availabilityCases {
            let plan = try #require(
                await CommitPlanner.plan(for: register, directPaste: availability)
            )
            #expect(plan.action == expectedAction)
            #expect(
                CommitPlanner.action(for: availability, register: register) == expectedAction
            )
            if expectedAction == .directPaste {
                #expect(plan.toast == nil)
            } else {
                #expect(plan.toast == .copyOnly)
            }
        }
    }

    @Test func commandVKeystrokeSpecUsesVKeyWithCommandDownAndUp() {
        #expect(CommandVPasteSpec.virtualKeyCode == 9)
        #expect(CommandVPasteSpec.includesCommandModifier)
        #expect(CommandVPasteSpec.postsKeyDownAndKeyUp)
    }

    @Test func directPasteDefaultsOnAndPersistsDeviceLocally() throws {
        let store = try StorageFixtures.makeStore()
        #expect(try store.directPasteEnabled())
        let before = try store.projectionSnapshot()

        try store.setDirectPasteEnabled(false)
        #expect(!(try store.directPasteEnabled()))
        #expect(try store.projectionSnapshot() == before)

        try store.setDirectPasteEnabled(true)
        #expect(try store.directPasteEnabled())
        #expect(try store.projectionSnapshot() == before)
    }

    @Test func directPasteSettingsMatchStatusFlagsForGeneralTab() {
        let ready = DirectPasteSettings(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: true
        )
        #expect(!ready.isRowDisabled)
        #expect(ready.canToggle)
        #expect(!ready.needsAccessibilityPermission)
        #expect(ready.accessibilityStatusText == nil)
        #expect(ready.openSystemSettingsButtonTitle == nil)
        #expect(DirectPasteSettings.title == "Enable Direct Paste")
        #expect(
            DirectPasteSettings.subtitle
                == "Automatically insert Registers into the active application"
        )

        let denied = DirectPasteSettings(
            status: DirectPasteStatus(
                isSupported: true,
                isEnabled: true,
                isAccessibilityGranted: false
            ))
        #expect(denied.needsAccessibilityPermission)
        #expect(denied.accessibilityStatusText == "Accessibility permission needed")
        #expect(denied.openSystemSettingsButtonTitle == "Open System Settings…")
        #expect(denied.status.accessibilityStatusText == "Accessibility permission needed")

        let disabled = DirectPasteSettings(
            isSupported: true,
            isEnabled: false,
            isAccessibilityGranted: false
        )
        #expect(!disabled.needsAccessibilityPermission)
        #expect(disabled.accessibilityStatusText == nil)
        #expect(disabled.openSystemSettingsButtonTitle == nil)

        let unsupported = DirectPasteSettings(status: .unsupported)
        #expect(unsupported.isRowDisabled)
        #expect(!unsupported.canToggle)
        #expect(!unsupported.isSupported)
        #expect(unsupported.accessibilityStatusText == nil)
    }

    @Test func explicitCommitWritesPayloadWhileBackgroundCapturePaused() async throws {
        let snapshot = CaptureTestSupport.snapshot(
            text: "Paused capture",
            extraRepresentations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: Data("rtf".utf8)
                )
            ]
        )
        let register = try DirectPasteFixture.register(snapshot: snapshot, text: "Paused capture")

        let copyPlan = try #require(
            await CommitPlanner.plan(
                for: register,
                directPaste: .unavailable,
                backgroundCapturePaused: true
            )
        )
        #expect(copyPlan.action == .copyOnly(ToastSpec.copyOnly(for: register)))
        #expect(copyPlan.pasteboardSnapshot == snapshot)

        let pasteboard = FakePasteboard()
        let presenter = FakeToastPresenter()
        var recorded: [Int] = []
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { recorded.append($0) }
        )
        let outcome = try executor.execute(copyPlan)
        #expect(outcome.changeCount == 1)
        #expect(pasteboard.writtenSnapshots == [snapshot])
        #expect(recorded == [1])
        #expect(presenter.specs == [ToastSpec.copyOnly(for: register)])

        let directAvailability = DirectPasteAvailability(
            isSupported: true,
            isEnabled: true,
            isAccessibilityGranted: true
        )
        let directPlan = try #require(
            await CommitPlanner.plan(
                for: register,
                directPaste: directAvailability,
                backgroundCapturePaused: true
            )
        )
        #expect(directPlan.action == .directPaste)
    }
}
