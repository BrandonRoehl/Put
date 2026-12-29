import AppKit

/// Injectable seam for the successful-commit sound.
@MainActor
protocol SoundPlaying: AnyObject {
    func playCommitSound()
}

/// Subtle system sound played once when a commit succeeds.
@MainActor
final class SystemSoundPlayer: SoundPlaying {
    static let soundName = "Pop"

    func playCommitSound() {
        NSSound(named: NSSound.Name(Self.soundName))?.play()
    }
}

/// Reads the device-local sound preference live so toggling applies without restart.
@MainActor
final class GatedCommitSoundPlayer: SoundPlaying {
    private let store: any PutStore
    private let player: any SoundPlaying

    init(store: any PutStore, player: (any SoundPlaying)? = nil) {
        self.store = store
        self.player = player ?? SystemSoundPlayer()
    }

    func playCommitSound() {
        guard (try? store.soundEffectsEnabled()) == true else {
            return
        }
        player.playCommitSound()
    }
}
