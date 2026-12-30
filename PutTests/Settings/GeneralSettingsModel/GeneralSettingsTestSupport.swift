import Foundation
import Testing

@testable import Put

enum FakeLaunchAtLoginError: Error {
    case failed
}

final class FakeLaunchAtLoginService: LaunchAtLoginServicing {
    var isEnabled: Bool
    var failsSet = false
    private(set) var setCalls: [Bool] = []

    init(isEnabled: Bool = false) {
        self.isEnabled = isEnabled
    }

    func setEnabled(_ enabled: Bool) throws {
        setCalls.append(enabled)
        if failsSet { throw FakeLaunchAtLoginError.failed }
        isEnabled = enabled
    }
}

final class FakeSoundPlayer: SoundPlaying {
    private(set) var playCount = 0

    func playCommitSound() {
        playCount += 1
    }
}

final class VisibilityRecorder {
    private(set) var values: [Bool] = []

    func record(_ visible: Bool) {
        values.append(visible)
    }
}

enum GeneralSettingsFixtures {
    static let base = CaptureTestSupport.baseTime

    static func makeModel(
        store: any PutStore,
        launch: FakeLaunchAtLoginService? = nil,
        directPaste: DirectPasteCoordinator? = nil,
        accessController: PasteboardAccessController? = nil,
        onAlwaysPastePlainTextChange: @escaping (Bool) -> Void = { _ in },
        onMenuBarVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onScreenSharingVisibilityChange: @escaping (Bool) -> Void = { _ in },
        onDataChange: @escaping () -> Void = {}
    ) -> GeneralSettingsModel {
        GeneralSettingsModel(
            store: store,
            launchAtLoginService: launch ?? FakeLaunchAtLoginService(isEnabled: true),
            directPasteCoordinator: directPaste,
            accessController: accessController,
            onAlwaysPastePlainTextChange: onAlwaysPastePlainTextChange,
            onMenuBarVisibilityChange: onMenuBarVisibilityChange,
            onScreenSharingVisibilityChange: onScreenSharingVisibilityChange,
            onDataChange: onDataChange
        )
    }

    static func saveText(
        _ text: String,
        on boardID: UUID,
        at date: Date,
        in store: any PutStore
    ) throws -> RegisterSnapshot {
        let register = RegisterSnapshot(
            id: UUID(),
            registerBinID: boardID,
            kind: .text,
            text: text,
            isSyncEligible: true,
            captureTime: date,
            entryTime: date,
            updatedAt: date
        )
        try store.saveRegister(register)
        return register
    }
}
