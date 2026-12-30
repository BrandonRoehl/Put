import Foundation
import Testing

@testable import Put

private struct SoundCommitHarness {
    let store: SwiftDataPutStore
    let sound: FakeSoundPlayer
    let pasteboard: FakePasteboard
    let presenter: FakeToastPresenter
    let accessibility: FakeAccessibilityTrustProvider
    let poster: FakePasteKeystrokePoster
    let previousApp: FakePreviousApp
    let coordinator: DirectPasteCoordinator

    init(soundEnabled: Bool) throws {
        let store = try StorageFixtures.makeStore()
        if soundEnabled {
            try store.setSoundEffectsEnabled(true)
        }
        let sound = FakeSoundPlayer()
        let pasteboard = FakePasteboard()
        let presenter = FakeToastPresenter()
        let accessibility = FakeAccessibilityTrustProvider()
        let poster = FakePasteKeystrokePoster()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { _ in },
            soundPlayer: GatedCommitSoundPlayer(store: store, player: sound)
        )
        self.store = store
        self.sound = sound
        self.pasteboard = pasteboard
        self.presenter = presenter
        self.accessibility = accessibility
        self.poster = poster
        self.previousApp = FakePreviousApp()
        self.coordinator = DirectPasteCoordinator(
            commitExecutor: executor,
            store: store,
            isSupported: true,
            accessibility: accessibility,
            pasteKeystroke: poster,
            clock: FakePasteClock(),
            openSystemSettings: {}
        )
    }

    @discardableResult
    func commit(
        _ register: RegisterSnapshot
    ) -> Task<Void, Never> {
        coordinator.commit(
            register,
            plainTextOnly: false,
            fileReferences: nil,
            previousApp: PreviousAppTarget(previousApp),
            beforeCompletion: {}
        )
    }
}

struct GeneralSettingsSoundTests {
    @Test func soundPlaysOnceOnCopyOnlyAndDirectPasteSuccessOnlyWhenEnabled() async throws {
        let enabledCopy = try SoundCommitHarness(soundEnabled: true)
        enabledCopy.accessibility.trusted = false
        enabledCopy.accessibility.promptResult = false
        await enabledCopy.commit(try DirectPasteFixture.register()).value
        #expect(enabledCopy.sound.playCount == 1)
        #expect(enabledCopy.presenter.specs == [.copyOnly])

        let enabledDirect = try SoundCommitHarness(soundEnabled: true)
        enabledDirect.accessibility.trusted = true
        enabledDirect.previousApp.frontmost = true
        await enabledDirect.commit(try DirectPasteFixture.register()).value
        #expect(enabledDirect.sound.playCount == 1)
        #expect(enabledDirect.poster.postCount == 1)
        #expect(enabledDirect.presenter.specs == [.directPaste])

        let disabled = try SoundCommitHarness(soundEnabled: false)
        await disabled.commit(try DirectPasteFixture.register()).value
        #expect(disabled.sound.playCount == 0)
        disabled.accessibility.trusted = true
        disabled.previousApp.frontmost = true
        await disabled.commit(try DirectPasteFixture.register()).value
        #expect(disabled.sound.playCount == 0)
    }

    @Test func noSoundOnWriteFailureMissingPayloadCaptureOrOverlayOpen() async throws {
        let failure = try SoundCommitHarness(soundEnabled: true)
        failure.pasteboard.writeError = .writeFailed
        await failure.commit(try DirectPasteFixture.register()).value
        #expect(failure.sound.playCount == 0)
        #expect(failure.presenter.specs.isEmpty)

        let missing = try SoundCommitHarness(soundEnabled: true)
        let empty = RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: .text,
            isSyncEligible: true
        )
        await missing.commit(empty).value
        #expect(missing.sound.playCount == 0)
        #expect(missing.presenter.specs.isEmpty)
        #expect(missing.pasteboard.writtenSnapshots.isEmpty)

        let gateStore = try StorageFixtures.makeStore()
        let gateSound = FakeSoundPlayer()
        let gate = GatedCommitSoundPlayer(store: gateStore, player: gateSound)
        gate.playCommitSound()
        #expect(gateSound.playCount == 0)
        try gateStore.setSoundEffectsEnabled(true)
        gate.playCommitSound()
        #expect(gateSound.playCount == 1)
        try gateStore.setSoundEffectsEnabled(false)
        gate.playCommitSound()
        #expect(gateSound.playCount == 1)

        let captureSound = FakeSoundPlayer()
        let capture = try CaptureHarness()
        _ = await capture.copy("Captured", at: CaptureTestSupport.baseTime)
        let overlay = OverlayStore(loader: LocalRegisterLoader())
        overlay.markPresented()
        overlay.markDismissed()
        #expect(captureSound.playCount == 0)
    }
}
