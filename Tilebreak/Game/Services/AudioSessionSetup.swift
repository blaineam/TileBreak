import AVFoundation
import Foundation

/// Single source of truth for the AVAudioSession configuration.
///
/// We use ``.ambient`` with ``.mixWithOthers`` so the game:
/// - **Respects the physical silent switch** — flipping the phone to
///   silent stops all game audio, which players expect.
/// - **Mixes politely with other audio apps** — if the user opens our
///   game while Music or a podcast is playing, we don't kill their
///   playback.
///
/// On top of that, ``MusicEngine`` itself checks
/// ``AVAudioSession.isOtherAudioPlaying`` before starting and observes
/// ``silenceSecondaryAudioHintNotification`` so our music stays off
/// while the user's own music is going.
enum AudioSessionSetup {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var configured = false

    static func configureOnce() {
        lock.lock()
        defer { lock.unlock() }
        guard !configured else { return }
        configured = true
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .ambient, mode: .default, options: [.mixWithOthers]
            )
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Audio is best-effort; the game still plays without it.
        }
    }

    /// True when another app (Music, podcasts, etc.) is currently playing.
    /// Our ``MusicEngine`` defers startup when this is true.
    static var isOtherAudioPlaying: Bool {
        AVAudioSession.sharedInstance().isOtherAudioPlaying
    }
}
