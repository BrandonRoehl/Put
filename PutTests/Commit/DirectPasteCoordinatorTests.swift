import Foundation
import Testing

@testable import Put

struct DirectPasteCoordinatorTests {
    @Test func noAccessibilityCheckUntilFirstCommitAndDenialFallsBackCopyOnly() async throws {
        let harness = try DirectPasteHarness()
        #expect(harness.accessibility.isTrustedCalls == 0)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.poster.postCount == 0)

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register).value

        #expect(harness.accessibility.isTrustedCalls == 1)
        #expect(harness.accessibility.promptCalls == 1)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.ownWrites.changeCounts == [1])
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.poster.postCount == 0)
        #expect(harness.dismissed)
        #expect(harness.previousApp.activateCalls == 1)

        _ = await harness.commit(register).value

        #expect(harness.accessibility.isTrustedCalls == 2)
        #expect(harness.accessibility.promptCalls == 1)
        #expect(harness.pasteboard.writtenSnapshots.count == 2)
        #expect(harness.ownWrites.changeCounts == [1, 2])
        #expect(harness.presenter.specs == [.copyOnly, .copyOnly])
        #expect(harness.poster.postCount == 0)
    }

    @Test func firstCommitPromptGrantPerformsDirectPaste() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.promptResult = true
        harness.previousApp.onActivate = { [weak previousApp = harness.previousApp] in
            previousApp?.frontmost = true
        }

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register).value

        #expect(harness.accessibility.isTrustedCalls == 1)
        #expect(harness.accessibility.promptCalls == 1)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.ownWrites.changeCounts == [1])
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.directPaste])
        #expect(harness.dismissed)
        #expect(harness.previousApp.activateCalls == 1)
    }

    @Test func grantedDirectPasteWaitsForFrontmostThenPostsOnceAndShowsDirectToast() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmostAfterChecks = 3
        harness.previousApp.activationResult = true

        let register = try DirectPasteFixture.register()
        _ = await harness.commit(register).value

        #expect(harness.accessibility.isTrustedCalls == 1)
        #expect(harness.accessibility.promptCalls == 0)
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.ownWrites.changeCounts == [1])
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.directPaste])
        #expect(harness.dismissed)
        #expect(harness.previousApp.activateCalls == 1)
        #expect(harness.previousApp.frontmostChecks == 3)
        #expect(harness.clock.sleeps.count == 2)
        #expect(harness.clock.sleeps.allSatisfy { $0 == .milliseconds(50) })
        let waited = harness.clock.nowDate.timeIntervalSince(DirectPasteFixture.base)
        #expect(abs(waited - 0.1) < 0.0001)
    }

    @Test func activationTimeoutPostsNothingAndShowsCopyOnlyToast() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = false

        let register = try DirectPasteFixture.register()
        let task = harness.commit(register)
        await task.value

        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.ownWrites.changeCounts == [1])
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.dismissed)
        #expect(harness.previousApp.activateCalls == 1)
        #expect(harness.clock.sleeps.count == 40)
        #expect(harness.clock.sleeps.allSatisfy { $0 == .milliseconds(50) })
        let waited = harness.clock.nowDate.timeIntervalSince(DirectPasteFixture.base)
        #expect(abs(waited - 2.0) < 0.0001)
        #expect(harness.previousApp.frontmostChecks > 1)
    }

    @Test func immediateActivationFailureAndNilPreviousAppFallBackCopyOnly() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.activationResult = false

        let register = try DirectPasteFixture.register()
        await harness.commit(register).value

        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly])
        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.ownWrites.changeCounts == [1])
        #expect(harness.dismissed)
        #expect(harness.previousApp.activateCalls == 1)
        #expect(harness.previousApp.frontmostChecks == 0)
        #expect(harness.clock.sleeps.isEmpty)

        var dismissedAgain = false
        let nilTask = harness.coordinator.commit(
            register,
            plainTextOnly: false,
            fileReferences: nil,
            previousApp: nil,
            beforeCompletion: { dismissedAgain = true }
        )
        await nilTask.value
        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs == [.copyOnly, .copyOnly])
        #expect(dismissedAgain)
    }

    @Test func writeFailurePostsNothingShowsNoToastAndLeavesOverlayOpen() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        harness.pasteboard.writeError = .writeFailed

        let register = try DirectPasteFixture.register()
        await harness.commit(register).value

        #expect(harness.poster.postCount == 0)
        #expect(harness.presenter.specs.isEmpty)
        #expect(harness.ownWrites.changeCounts.isEmpty)
        #expect(!harness.dismissed)
        #expect(harness.previousApp.activateCalls == 0)
    }

    @Test func richAndPlainPayloadsBothWorkThroughDirectPaste() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let richSnapshot = PasteboardSnapshot(items: [
            PasteboardItemSnapshot(representations: [
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.rtf,
                    data: Data("rtf".utf8)
                ),
                PasteboardRepresentationSnapshot(
                    type: PasteboardTypeName.utf8PlainText,
                    data: Data("Hello rich".utf8)
                ),
            ])
        ])
        let register = try DirectPasteFixture.register(
            snapshot: richSnapshot,
            text: "Hello rich",
            kind: .richText
        )

        _ = await harness.commit(register).value
        #expect(harness.pasteboard.writtenSnapshots.last == richSnapshot)
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [ToastSpec.directPaste(for: register)])
        #expect(ToastSpec.directPaste(for: register).message == "Rich text put directly")

        _ = await harness.commit(register, plainTextOnly: true).value
        #expect(harness.pasteboard.writtenSnapshots.last == .plainText("Hello rich"))
        #expect(harness.poster.postCount == 2)
        #expect(
            harness.presenter.specs == [
                ToastSpec.directPaste(for: register),
                ToastSpec.directPaste(for: register),
            ]
        )
        #expect(harness.ownWrites.changeCounts == [1, 2])
    }

    @Test func explicitDirectPasteCommitIgnoresBackgroundCapturePause() async throws {
        let harness = try DirectPasteHarness()
        harness.accessibility.trusted = true
        harness.previousApp.frontmost = true
        let register = try DirectPasteFixture.register()

        _ = await harness.commit(register, backgroundCapturePaused: true).value

        #expect(harness.pasteboard.writtenSnapshots == [.plainText("Clip")])
        #expect(harness.poster.postCount == 1)
        #expect(harness.presenter.specs == [.directPaste])
    }
}
