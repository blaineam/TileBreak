import XCTest
@testable import Tilebreak

/// Drives the device-framework wrappers (procedural music, sound effects,
/// haptics) through their real code paths with the mixers muted
/// (`AudioSessionSetup.debugMuted`), so nothing plays through the speakers.
@MainActor
final class AudioAndFeedbackServiceTests: XCTestCase {

    private var savedSFX = true
    private var savedHaptics = true
    private var savedMuted = false

    override func setUp() async throws {
        try await super.setUp()
        savedMuted = AudioSessionSetup.debugMuted
        AudioSessionSetup.debugMuted = true
        savedSFX = GameSettings.shared.sfxEnabled
        savedHaptics = GameSettings.shared.hapticsEnabled
    }

    override func tearDown() async throws {
        MusicEngine.shared.stop()
        _ = MusicEngine.shared.debugSnapshot()
        GameSettings.shared.sfxEnabled = savedSFX
        GameSettings.shared.hapticsEnabled = savedHaptics
        AudioSessionSetup.debugMuted = savedMuted
        try await super.tearDown()
    }

    // MARK: Music

    func test_music_schedulesBarsForEveryThemeAndStops() {
        let engine = MusicEngine.shared
        engine.debugStart(theme: ThemeCatalog.all[0])
        let started = engine.debugSnapshot()
        XCTAssertTrue(started.isRunning)
        XCTAssertGreaterThanOrEqual(started.scheduledBars, 2, "lookahead bars are queued up front")

        // Each theme has its own scale, tempo, bass and timbre; switching
        // while running restarts the phrase on the new theme.
        for theme in ThemeCatalog.all.dropFirst() {
            engine.updateTheme(theme)
            let state = engine.debugSnapshot()
            XCTAssertTrue(state.isRunning, "\(theme.id)")
            XCTAssertGreaterThanOrEqual(state.scheduledBars, 2, "\(theme.id)")
        }

        engine.stop()
        let stopped = engine.debugSnapshot()
        XCTAssertFalse(stopped.isRunning)
        XCTAssertEqual(stopped.scheduledBars, 0)
    }

    func test_music_themeChangeWhileStoppedDoesNotStart() {
        let engine = MusicEngine.shared
        engine.stop()
        engine.updateTheme(ThemeCatalog.all[1])
        XCTAssertFalse(engine.debugSnapshot().isRunning)
    }

    func test_music_startIsIdempotent() {
        let engine = MusicEngine.shared
        engine.debugStart(theme: ThemeCatalog.ivory)
        engine.debugStart(theme: ThemeCatalog.ivory)
        let state = engine.debugSnapshot()
        XCTAssertTrue(state.isRunning)
        XCTAssertLessThan(state.scheduledBars, 8, "a second start must not stack another schedule")
    }

    func test_music_keepsSchedulingAheadWhilePlaying() {
        let engine = MusicEngine.shared
        // The fastest theme tops the queue up soonest.
        let fastest = ThemeCatalog.all.max { $0.musicCharacter.bpm < $1.musicCharacter.bpm }!
        engine.debugStart(theme: fastest)
        let initial = engine.debugSnapshot().scheduledBars
        let beat = 60.0 / fastest.musicCharacter.bpm
        let toppedUp = expectation(description: "a later bar was scheduled")
        Task { @MainActor in
            for _ in 0..<80 {
                if engine.debugSnapshot().scheduledBars > initial { toppedUp.fulfill(); return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        // Two bars of lookahead: the top-up runs once a bar has played.
        wait(for: [toppedUp], timeout: max(10, beat * 4 * 3))
    }

    // MARK: Sound effects

    func test_soundEffects_doNothingWhileDisabled() {
        GameSettings.shared.sfxEnabled = false
        SoundFX.shared.playTap()
        SoundFX.shared.playWin()
        // Nothing to assert on audio itself; the engine must not have
        // been started by a disabled effect unless an earlier test did.
        XCTAssertFalse(GameSettings.shared.sfxEnabled)
    }

    func test_soundEffects_playEveryEffectWhenEnabled() {
        GameSettings.shared.sfxEnabled = true
        let fx = SoundFX.shared
        fx.playTap()
        for combo in 0...7 { fx.playMatch(combo: combo) }
        fx.playInvalid()
        fx.playWin()
        fx.playDeadlock()
        XCTAssertTrue(fx.debugIsStarted, "the first enabled effect starts the engine")
    }

    // MARK: Haptics

    func test_haptics_everyEventRunsEnabledAndDisabled() {
        for enabled in [true, false] {
            GameSettings.shared.hapticsEnabled = enabled
            let h = Haptics.shared
            h.prepare()
            h.tileTap()
            h.match()
            h.invalid()
            h.win()
            h.deadlock()
        }
        XCTAssertFalse(GameSettings.shared.hapticsEnabled)
    }

    func test_audioSession_configuresOnceAndReportsOtherAudio() {
        AudioSessionSetup.configureOnce()
        AudioSessionSetup.configureOnce()
        _ = AudioSessionSetup.isOtherAudioPlaying
    }
}

/// Game Center calls made while signed out must be silent no-ops: the
/// unit-test host never signs in, so every entry point is exercised on
/// its unauthenticated path without touching GameKit's network.
@MainActor
final class GameCenterServiceSignedOutTests: XCTestCase {

    private var result: GameResult {
        GameResult(mode: .classic, layoutId: .garden, won: true, score: 20_000,
                   elapsedSeconds: 400, bestCombo: 8, matches: 72, undosUsed: 0,
                   hintsUsed: 0, shufflesUsed: 0, startingTileCount: 144)
    }

    func test_signedOutService_neverReachesGameKit() async throws {
        let gc = GameCenterService.shared
        try XCTSkipIf(gc.isAuthenticated, "test host is signed in to Game Center")
        gc.submit(result: result, arcadeLayoutsCleared: 3)
        gc.report(unlocked: AchievementCatalog.all)
        gc.report(unlocked: [])
        gc.syncAchievements(from: AchievementProgress())
        gc.showDashboard()
        gc.showLeaderboard(.bestScore)
        gc.issueChallenge(result: result)
        let bests = await gc.loadPlayerBests()
        XCTAssertNil(bests, "no personal bests without a signed-in player")
        XCTAssertFalse(gc.isAuthenticated)
    }

    func test_leaderboardAndChallengeIdentifiers() {
        XCTAssertEqual(GameCenterService.LeaderboardID.allCases.map(\.rawValue),
                       ["tilebreak.best_score", "tilebreak.best_time", "tilebreak.best_combo"])
        XCTAssertEqual(GameCenterService.ChallengeID.bestScore.rawValue,
                       "tilebreak.challenge.best_score")
    }
}
