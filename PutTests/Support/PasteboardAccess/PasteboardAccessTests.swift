import AppKit
import Foundation
import Testing

@testable import Put

struct PasteboardAccessTests {
    @Test func classifiesStatesLabelsRestrictionsAndSettingsAvailability() {
        #expect(PasteboardAccessStatus.allCases.count == 4)
        #expect(PasteboardAccessStatus.allowed.displayLabel == "Allowed")
        #expect(PasteboardAccessStatus.notRequestedYet.displayLabel == "Not requested yet")
        #expect(PasteboardAccessStatus.asksEachTime.displayLabel == "Asks each time")
        #expect(PasteboardAccessStatus.denied.displayLabel == "Denied")

        #expect(!PasteboardAccessStatus.allowed.isRestricted)
        #expect(!PasteboardAccessStatus.notRequestedYet.isRestricted)
        #expect(PasteboardAccessStatus.asksEachTime.isRestricted)
        #expect(PasteboardAccessStatus.denied.isRestricted)

        #expect(PasteboardAccessStatus.allowed.allowsBackgroundCapture)
        #expect(PasteboardAccessStatus.notRequestedYet.allowsBackgroundCapture)
        #expect(!PasteboardAccessStatus.asksEachTime.allowsBackgroundCapture)
        #expect(!PasteboardAccessStatus.denied.allowsBackgroundCapture)

        #expect(!PasteboardAccessStatus.notRequestedYet.isListedInSystemSettings)
        #expect(PasteboardAccessStatus.allowed.isListedInSystemSettings)
        #expect(PasteboardAccessStatus.asksEachTime.isListedInSystemSettings)
        #expect(PasteboardAccessStatus.denied.isListedInSystemSettings)

        #expect(!PasteboardAccessStatus.allowed.isOpenSystemSettingsAvailable)
        #expect(!PasteboardAccessStatus.notRequestedYet.isOpenSystemSettingsAvailable)
        #expect(PasteboardAccessStatus.asksEachTime.isOpenSystemSettingsAvailable)
        #expect(PasteboardAccessStatus.denied.isOpenSystemSettingsAvailable)

        if #available(macOS 15.4, *) {
            #expect(PasteboardAccessStatus(accessBehavior: .alwaysAllow) == .allowed)
            #expect(PasteboardAccessStatus(accessBehavior: .default) == .notRequestedYet)
            #expect(PasteboardAccessStatus(accessBehavior: .ask) == .asksEachTime)
            #expect(PasteboardAccessStatus(accessBehavior: .alwaysDeny) == .denied)
        }
    }

    @Test func settingsDataAndBannerMatchSpecForAllStates() {
        #expect(PasteboardAccessSettings.title == "Pasteboard access")
        #expect(PasteboardAccessSettings.openSystemSettingsTitle == "Open System Settings…")
        #expect(
            PasteboardAccessSettings.systemSettingsURL.absoluteString.contains("Privacy_Pasteboard")
        )
        #expect(
            PasteboardAccessSettings.legacySystemSettingsURL.absoluteString
                .contains("Privacy_Pasteboard")
        )
        #expect(
            PasteboardAccessBanner.message
                == "Put can't read the clipboard. Allow Pasteboard access in System Settings."
        )
        #expect(PasteboardAccessBanner.openSystemSettingsTitle == "Open System Settings")

        let expected: [(PasteboardAccessStatus, String, Bool, Bool)] = [
            (.allowed, "Allowed", false, false),
            (.notRequestedYet, "Not requested yet", false, false),
            (.asksEachTime, "Asks each time", true, true),
            (.denied, "Denied", true, true),
        ]
        for (status, label, restricted, openAvailable) in expected {
            let settings = PasteboardAccessSettings(status: status)
            #expect(settings.status == status)
            #expect(settings.displayLabel == label)
            #expect(settings.statusLabel == label)
            #expect(settings.isRestricted == restricted)
            #expect(settings.isOpenSystemSettingsAvailable == openAvailable)
            #expect(
                settings.openSystemSettingsButtonTitle
                    == (openAvailable ? "Open System Settings…" : nil)
            )
            #expect(settings.showsPrivacyBanner == restricted)

            let banner = PasteboardAccessBanner(status: status)
            #expect(banner.isVisible == restricted)
            #expect(banner.showsOpenSystemSettings == openAvailable)
            #expect(banner.openButtonTitle == "Open System Settings")
        }
    }

    @Test func initializingMonitorAndAccessServiceNeverReadsClipboard() async throws {
        let access = FakePasteboardAccessProvider(status: .notRequestedYet)
        let harness = try CaptureHarness(accessProvider: access)
        #expect(harness.pasteboard.readCount == 0)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)

        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            openSystemSettings: {}
        )
        #expect(controller.status == .notRequestedYet)
        #expect(access.reads == 2)
        #expect(harness.pasteboard.readCount == 0)
        #expect(harness.pasteboard.writtenSnapshots.isEmpty)

        let restricted = FakePasteboardAccessProvider(status: .asksEachTime)
        let restrictedHarness = try CaptureHarness(accessProvider: restricted)
        #expect(restrictedHarness.pasteboard.readCount == 0)
        #expect(restrictedHarness.pasteboard.writtenSnapshots.isEmpty)
        #expect(await restrictedHarness.monitor.pollOnce() == .skipped(.backgroundCapturePaused))
        #expect(restrictedHarness.pasteboard.readCount == 0)
        #expect(restrictedHarness.pasteboard.writtenSnapshots.isEmpty)
    }

    @Test func openSystemSettingsHookOnlyFiresWhenAvailable() {
        let access = FakePasteboardAccessProvider(status: .allowed)
        let recorder = PasteboardSettingsOpenRecorder()
        let controller = PasteboardAccessController(
            provider: access,
            clock: YieldingClipboardClock(),
            openSystemSettings: { recorder.record() }
        )

        for status in [
            PasteboardAccessStatus.allowed,
            .notRequestedYet,
            .asksEachTime,
            .denied,
        ] {
            access.status = status
            controller.refresh()
            let before = recorder.callCount
            controller.openSystemSettings()
            let expected = status.isOpenSystemSettingsAvailable ? before + 1 : before
            #expect(recorder.callCount == expected)
        }
    }

    @Test func noPasteboardPurposeStringOrEntitlementIsAdded() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let pasteboardInfoKeys = info.keys.filter {
            $0.localizedCaseInsensitiveContains("pasteboard")
        }
        #expect(pasteboardInfoKeys.isEmpty)

        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let config = try String(
            contentsOf: repoRoot.appendingPathComponent("Config/Put.xcconfig"),
            encoding: .utf8
        )
        #expect(!config.localizedCaseInsensitiveContains("pasteboard"))
    }
}
