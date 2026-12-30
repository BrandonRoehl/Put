import Foundation

struct CommitOutcome: Equatable, Sendable {
    var plan: CommitPlan
    var changeCount: Int
}

/// Executes a commit write, records the exact resulting change count, and presents toast specs.
final class CommitExecutor {
    private let pasteboard: any PasteboardAdapter
    private let toastPresenter: any ToastPresenting
    private let recordOwnWrite: (Int) -> Void
    private let soundPlayer: (any SoundPlaying)?
    private let imageExportMaintenance: (any ImageExportMaintaining)?

    init(
        pasteboard: any PasteboardAdapter,
        toastPresenter: any ToastPresenting,
        recordOwnWrite: @escaping (Int) -> Void,
        soundPlayer: (any SoundPlaying)? = nil,
        imageExportMaintenance: (any ImageExportMaintaining)? = nil
    ) {
        self.pasteboard = pasteboard
        self.toastPresenter = toastPresenter
        self.recordOwnWrite = recordOwnWrite
        self.soundPlayer = soundPlayer
        self.imageExportMaintenance = imageExportMaintenance
    }

    /// Writes the planned payload and records its exact change count without presenting a toast.
    @discardableResult
    func write(
        _ plan: CommitPlan,
        beforeCompletion: (() -> Void)? = nil
    ) throws -> CommitOutcome {
        let changeCount = try pasteboard.write(plan.pasteboardSnapshot)
        recordOwnWrite(changeCount)
        imageExportMaintenance?.recordPasteboardSnapshot(plan.pasteboardSnapshot)
        soundPlayer?.playCommitSound()
        beforeCompletion?()
        return CommitOutcome(plan: plan, changeCount: changeCount)
    }

    func show(_ spec: ToastSpec) {
        toastPresenter.show(spec)
    }

    /// Writes and presents the copy-only toast; Direct Paste commits present no toast here.
    @discardableResult
    func execute(
        _ plan: CommitPlan,
        beforeToast: (() -> Void)? = nil
    ) throws -> CommitOutcome {
        let outcome = try write(plan, beforeCompletion: beforeToast)
        if case .copyOnly(let toast) = plan.action {
            toastPresenter.show(toast)
        }
        return outcome
    }
}
