import Foundation
import Testing

@testable import Put

final class FakeAccessibilityTrustProvider: AccessibilityTrustProviding {
    var trusted = false
    var promptResult: Bool?
    var onPrompt: (() -> Void)?
    private(set) var isTrustedCalls = 0
    private(set) var promptCalls = 0
    private(set) var isTrustedOnMainThreads: [Bool] = []
    private(set) var promptsOnMainThreads: [Bool] = []

    func isTrusted() -> Bool {
        isTrustedCalls += 1
        isTrustedOnMainThreads.append(testIsMainThread())
        return trusted
    }

    @discardableResult
    func requestPrompt() -> Bool {
        promptCalls += 1
        promptsOnMainThreads.append(testIsMainThread())
        onPrompt?()
        return promptResult ?? trusted
    }
}

final class FakePasteKeystrokePoster: PasteKeystrokePosting {
    var result = true
    private(set) var postCount = 0
    private(set) var postsOnMainThread: [Bool] = []

    @discardableResult
    func postCommandV() -> Bool {
        postCount += 1
        postsOnMainThread.append(testIsMainThread())
        return result
    }
}

final class FakePasteClock: ClipboardClock {
    var nowDate = CaptureTestSupport.baseTime
    private(set) var sleeps: [Duration] = []

    func now() -> Date {
        nowDate
    }

    func sleep(for duration: Duration) async throws {
        sleeps.append(duration)
        let components = duration.components
        let seconds =
            Double(components.seconds)
            + Double(components.attoseconds) / 1_000_000_000_000_000_000
        nowDate = nowDate.addingTimeInterval(seconds)
    }
}

final class FakePreviousApp: PreviousAppActivating, FrontmostAppChecking {
    var activationResult = true
    var frontmost = false
    var frontmostAfterChecks: Int?
    var onActivate: (() -> Void)?
    private(set) var activateCalls = 0
    private(set) var frontmostChecks = 0
    private(set) var activationsOnMainThread: [Bool] = []

    @discardableResult
    func activate() -> Bool {
        activateCalls += 1
        activationsOnMainThread.append(testIsMainThread())
        onActivate?()
        return activationResult
    }

    func isFrontmost() -> Bool {
        frontmostChecks += 1
        if let frontmostAfterChecks, frontmostChecks >= frontmostAfterChecks {
            return true
        }
        return frontmost
    }
}

final class OwnWriteRecorder {
    private(set) var changeCounts: [Int] = []

    func record(_ changeCount: Int) {
        changeCounts.append(changeCount)
    }
}

final class ActionRecorder {
    private(set) var callCount = 0

    func record() {
        callCount += 1
    }
}

enum DirectPasteFixture {
    static let base = CaptureTestSupport.baseTime

    static func register(
        snapshot: PasteboardSnapshot? = .plainText("Clip"),
        text: String? = "Clip",
        kind: RegisterKind = .text
    ) throws -> RegisterSnapshot {
        RegisterSnapshot(
            id: UUID(),
            registerBinID: RegisterBinIdentifiers.clipboardHistory,
            kind: kind,
            text: text,
            snapshotPayload: try snapshot.map { try JSONEncoder().encode($0) },
            isSyncEligible: true,
            captureTime: base,
            entryTime: base,
            updatedAt: base
        )
    }
}

final class DirectPasteHarness {
    let store: SwiftDataPutStore
    let pasteboard: FakePasteboard
    let presenter: FakeToastPresenter
    let accessibility: FakeAccessibilityTrustProvider
    let poster: FakePasteKeystrokePoster
    let clock: FakePasteClock
    let ownWrites: OwnWriteRecorder
    let openSettingsCalls: ActionRecorder
    let previousApp: FakePreviousApp
    let commitExecutor: CommitExecutor
    let coordinator: DirectPasteCoordinator
    var dismissed = false

    init(
        isSupported: Bool = true,
        store: SwiftDataPutStore? = nil,
        planner: (any CommitPlanning)? = nil,
        activationWaiter: (any DirectPasteActivationWaiting)? = nil,
        imageExporter: (any ImageFileExporting)? = nil,
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) throws {
        let store = try store ?? StorageFixtures.makeStore()
        let pasteboard = FakePasteboard()
        let presenter = FakeToastPresenter()
        let accessibility = FakeAccessibilityTrustProvider()
        let poster = FakePasteKeystrokePoster()
        let clock = FakePasteClock()
        let ownWrites = OwnWriteRecorder()
        let openSettingsCalls = ActionRecorder()
        self.store = store
        self.pasteboard = pasteboard
        self.presenter = presenter
        self.accessibility = accessibility
        self.poster = poster
        self.clock = clock
        self.ownWrites = ownWrites
        self.openSettingsCalls = openSettingsCalls
        self.previousApp = FakePreviousApp()
        let executor = CommitExecutor(
            pasteboard: pasteboard,
            toastPresenter: presenter,
            recordOwnWrite: { ownWrites.record($0) },
            imageExportMaintenance: imageExportMaintenance
        )
        self.commitExecutor = executor
        self.coordinator = DirectPasteCoordinator(
            commitExecutor: executor,
            commitPlanner: planner,
            store: store,
            imageExporter: imageExporter,
            isSupported: isSupported,
            accessibility: accessibility,
            pasteKeystroke: poster,
            activationWaiter: activationWaiter,
            clock: clock,
            openSystemSettings: { openSettingsCalls.record() }
        )
    }

    @discardableResult
    func commit(
        _ register: RegisterSnapshot,
        plainTextOnly: Bool = false,
        fileReferences: (any CommitFileResolving)? = nil,
        backgroundCapturePaused: Bool = false,
        previousApp: FakePreviousApp? = nil
    ) -> Task<Void, Never> {
        let target = previousApp ?? self.previousApp
        return coordinator.commit(
            register,
            plainTextOnly: plainTextOnly,
            fileReferences: fileReferences,
            previousApp: PreviousAppTarget(target),
            beforeCompletion: { [weak self] in self?.dismissed = true },
            backgroundCapturePaused: backgroundCapturePaused
        )
    }
}

extension ToastSpec {
    /// Test fixture for a plain Text Register copy-only toast.
    static let copyOnly = ToastSpec(
        message: "Text put on system clipboard",
        keycap: "⌘V",
        fadeIn: defaultFadeIn,
        hold: defaultHold,
        fadeOut: defaultFadeOut
    )

    /// Test fixture for a plain Text Register Direct Paste toast.
    static let directPaste = ToastSpec(
        message: "Text put directly",
        keycap: nil,
        fadeIn: defaultFadeIn,
        hold: defaultHold,
        fadeOut: defaultFadeOut
    )
}
