import SwiftUI
import MillerKit
import SpriteKit
import UIKit

struct GameView: View {
    @EnvironmentObject private var rating: RatingManager
    @State private var game: GameState
    @State private var scene: BoardScene
    @State private var tickTimer: Timer?
    @State private var showPause: Bool = false
    @State private var showTutorial: Bool = false
    @State private var winConfettiPlayed: Bool = false
    @State private var newHighScoreRank: Int?
    /// Local personal bests as they stood *before* this game was recorded.
    @State private var previousBests: EndOverlay.PreviousBests?
    /// Achievements unlocked by the game that just finished.
    @State private var newAchievements: [Achievement] = []
    /// Guards against recording the same finished game twice — both the
    /// win and the deadlock-confirm paths can reach the end screen.
    @State private var didRecordResult: Bool = false
    /// When true we show the deadlock overlay offering a shuffle rescue
    /// instead of ending the game outright. Cleared on shuffle accept.
    @State private var showDeadlockPrompt: Bool = false
    /// True once the user has dismissed the deadlock prompt (chose End
    /// Game) — only then do we show the final EndOverlay.
    @State private var didConfirmGameOver: Bool = false
    /// Set when a rescue shuffle could not produce a playable board. The
    /// prompt stays up and explains itself rather than ending the game
    /// for the player. Should be unreachable now that the shuffler can
    /// relocate tiles, but the game never ends itself on our behalf.
    @State private var rescueUnavailable: Bool = false
    @Bindable private var settings = GameSettings.shared
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    /// UI-test bridge: bumped after every board node rebuild.
    @State private var tileBridgeGeneration = 0
    #endif

    /// Called when the user chooses "Quit" so the host can pop back home.
    let onQuit: () -> Void
    /// If non-nil, restore from this snapshot instead of starting fresh.
    let resume: SavedGame?

    init(onQuit: @escaping () -> Void = {}, resume: SavedGame? = nil) {
        let settings = GameSettings.shared
        let state: GameState
        if let resume, let restored = GameState.restored(from: resume) {
            state = restored
        } else {
            state = GameState(layout: settings.layout, rules: settings.rules)
        }
        _game = State(initialValue: state)
        _scene = State(initialValue: BoardScene())
        self.onQuit = onQuit
        self.resume = resume
    }

    var body: some View {
        ZStack {
            ThemedBackground(theme: settings.theme)
            SpriteView(scene: scene, options: [.ignoresSiblingOrder, .allowsTransparency])
                .ignoresSafeArea()
            #if DEBUG
            if UITestMode.isActive {
                TileAccessibilityBridge(game: game, scene: scene,
                                        generation: tileBridgeGeneration)
            }
            #endif
            GeometryReader { proxy in
                let wide = PlayLayout.isWide(proxy.size)
                Group {
                    if wide {
                        // Two columns: HUD stats and tools down the left,
                        // the board scaled up to the full height beside
                        // them. This view sits inside the safe area, so
                        // the Duo's clock/Wi-Fi column on the trailing
                        // edge stays clear of everything.
                        HStack(spacing: 0) {
                            VStack(spacing: 12) {
                                Spacer(minLength: 0)
                                HUDView(game: game, vertical: true)
                                HUDControls(game: game, grid: true) {
                                    pause()
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(width: PlayLayout.sideColumnWidth)
                            .padding(.leading, PlayLayout.gutter)
                            Spacer(minLength: 0)
                        }
                    } else {
                        VStack(spacing: 10) {
                            HUDView(game: game)
                                .padding(.horizontal, 14)
                                .padding(.top, 6)
                            Spacer()
                            HUDControls(game: game) {
                                pause()
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 16)
                        }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .onAppear { applyReserves(wide: wide, insets: proxy.safeAreaInsets) }
                .onChange(of: wide) { _, now in
                    applyReserves(wide: now, insets: proxy.safeAreaInsets)
                }
                .onChange(of: proxy.safeAreaInsets) { _, now in
                    applyReserves(wide: wide, insets: now)
                }
            }

            if showPause {
                PauseOverlay(
                    onResume: { resumeGame() },
                    onRestart: { restart() },
                    onHowToPlay: {
                        showPause = false
                        showTutorial = true
                    },
                    onQuit: {
                        snapshotToDisk()
                        showPause = false
                        onQuit()
                    }
                )
            }

            if game.didWin || (game.didDeadlock && didConfirmGameOver) {
                EndOverlay(
                    game: game,
                    newHighScoreRank: newHighScoreRank,
                    previousBests: previousBests,
                    newAchievements: newAchievements,
                    onPlayAgain: { restart() },
                    onHome: { onQuit() }
                )
            } else if showDeadlockPrompt {
                DeadlockOverlay(
                    rescueUnavailable: rescueUnavailable,
                    onShuffle: { acceptShuffleRescue() },
                    onEndGame: {
                        didConfirmGameOver = true
                        showDeadlockPrompt = false
                        // A board that ended in a dead end still counts
                        // toward games played and breaks tool-free runs.
                        recordAchievements()
                        PersistenceStore.clearSavedGame()
                    }
                )
            }

            if showTutorial {
                TutorialView {
                    showTutorial = false
                    showPause = true
                }
                .transition(.opacity)
            }
        }
        .onAppear { setup() }
        .onDisappear {
            // Navigating away stops the clock explicitly. Previously the
            // tick timer was invalidated here but the clock kept running,
            // so every second spent off this screen was still counted as
            // play time the moment the view came back.
            game.stopClock()
            snapshotToDisk()
            tickTimer?.invalidate()
            tickTimer = nil
        }
        // Backgrounding is the pause trigger — *only* backgrounding.
        //
        // This used to pause on `willResignActiveNotification`, which
        // was wrong on iPadOS: resigning active is also what happens
        // when a window loses focus, gets dragged, or is resized in
        // Stage Manager or Split View, and a notification banner does
        // it everywhere. The board is still on screen and still
        // playable in every one of those cases, so pausing there just
        // froze the game under an overlay the player never asked for.
        //
        // `didEnterBackgroundNotification` is the honest signal for
        // "the player can no longer see this board", and it fires
        // promptly — which is why `scenePhase` alone was never enough:
        // its onChange can arrive well after the app actually left the
        // foreground (iOS grants ~30s of background execution, and the
        // tick timer happily accrues play time for all of it), and a
        // background *launch* delivers no onChange at all.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didEnterBackgroundNotification)) { _ in
            guard !game.didWin, !game.didDeadlock else { return }
            snapshotToDisk()
            pause()
        }
        // Losing key/active status is not a pause, but it *is* the last
        // reliable moment before the system could kill us, so the
        // snapshot still happens here. No state change, nothing frozen.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.willResignActiveNotification)) { _ in
            snapshotToDisk()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification)) { _ in
            // Returning does NOT auto-resume: the pause overlay stays up
            // until the player dismisses it. Re-arm the tick so the
            // frozen time renders, and re-sync the scene in case it was
            // rebuilt (resize, rotation) while we were away.
            startTicking()
            syncScene()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .background:
                if !game.didWin && !game.didDeadlock {
                    snapshotToDisk()
                    pause()
                }
                MusicEngine.shared.stop()
            case .active:
                startTicking()
                MusicEngine.shared.startIfEnabled(theme: settings.theme)
                syncScene()
            default:
                // `.inactive` on iPadOS means unfocused or mid-resize.
                // The board stays live.
                break
            }
        }
        .requestReviewAfterSuccess(rating, when: game.didWin)
        .onChange(of: game.didWin) { _, win in
            if win {
                // Counted here and nowhere else: a cleared board is the only
                // thing in this app that qualifies as a completed, valuable
                // outcome. Deadlocks and quits deliberately don't count.
                rating.recordSignificantAction()
                Haptics.shared.win()
                SoundFX.shared.playWin()
                if !winConfettiPlayed {
                    winConfettiPlayed = true
                    scene.playWinConfetti()
                }
                scene.inputEnabled = false
                recordHighScore()
                recordAchievements()
                PersistenceStore.clearSavedGame()
            }
        }
        .onChange(of: game.didDeadlock) { _, dead in
            if dead {
                Haptics.shared.deadlock()
                SoundFX.shared.playDeadlock()
                scene.inputEnabled = false
                // Offer the player a rescue shuffle before ending the
                // game. They still pay the standard shuffle penalty.
                withAnimation(.easeOut(duration: 0.18)) {
                    showDeadlockPrompt = true
                }
            }
        }
        .onChange(of: tupleId(of: game.hintedPair)) { _, _ in
            scene.setHinted(game.hintedPair)
        }
        .onChange(of: game.shuffleGeneration) { _, _ in
            scene.refreshAfterShuffle(game.board)
        }
        .onChange(of: game.undoGeneration) { _, _ in
            // Undo restored a matched pair: rebuild from the live state so
            // the two tiles are back on screen (and tappable).
            scene.syncToLiveState(force: true)
        }
        .onChange(of: settings.themeId) { _, _ in
            scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
            MusicEngine.shared.updateTheme(settings.theme)
        }
        .onChange(of: settings.faceSetId) { _, _ in
            scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
        }
        .onChange(of: CollectionStore.shared.isUnlocked) { _, _ in
            // The Collection was bought, restored or refunded: re-skin the board.
            scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
            MusicEngine.shared.updateTheme(settings.theme)
        }
        .onChange(of: settings.activeLayoutId) { _, _ in
            // Layout change is a fresh game by definition — applies live.
            restart()
        }
        .onChange(of: settings.mode) { _, _ in
            // Switching mode changes the board size; same deal as a
            // layout change.
            restart()
        }
        .onChange(of: settings.musicEnabled) { _, enabled in
            if enabled {
                MusicEngine.shared.startIfEnabled(theme: settings.theme)
            } else {
                MusicEngine.shared.stop()
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// Tells the board where the wide layout's side column ends. Reserves
    /// are in scene space, which spans the full screen, so the safe-area
    /// insets are added back in. nil restores the stacked reserves.
    private func applyReserves(wide: Bool, insets: EdgeInsets) {
        guard wide else {
            scene.reserves = nil
            return
        }
        let g = PlayLayout.gutter
        scene.reserves = BoardMetrics.Reserves(
            top: insets.top + g,
            leading: insets.leading + g + PlayLayout.sideColumnWidth + g,
            bottom: insets.bottom + g,
            trailing: insets.trailing + g
        )
    }

    private func setup() {
        // Placeholder size only until the SKView hands over its real
        // frame. Guarded because setup() runs on every appearance: once
        // the view has established a real size, stomping it back to the
        // iPhone default costs two full board rebuilds and, on iPad,
        // briefly draws the board at the wrong scale.
        if scene.size.width < 2 || scene.size.height < 2 {
            scene.size = CGSize(width: 390, height: 844)
        }
        scene.scaleMode = .resizeFill
        scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
        scene.inputEnabled = true

        // The scene rebuilds itself whenever its size changes (an
        // iPadOS window resize, a rotation). It reads the live game
        // state to do it — rebuilding from a cached board would put
        // matched tiles back on screen as nodes the game no longer
        // knows, and every tap on the board would be ignored.
        scene.liveState = {
            BoardScene.LiveState(
                board: game.board,
                selectedTileId: game.selectedTileId,
                hintedPair: game.hintedPair
            )
        }
        scene.onTap = { tileId in
            game.tap(tileId: tileId)
        }
        scene.onMatchScored = { _, _ in
            game.lastAward
        }
        #if DEBUG
        if UITestMode.isActive {
            scene.onNodesRebuilt = {
                Task { @MainActor in tileBridgeGeneration &+= 1 }
            }
            tileBridgeGeneration &+= 1
        }
        #endif

        // Resume the clock only when we're genuinely on screen and active.
        // `scenePhase` is deliberately not the sole authority here: a
        // background *launch* never delivers an onChange, so a game
        // restored in that state would otherwise start its clock while
        // the player can't see it. Reading the live application state
        // covers that case.
        if UIApplication.shared.applicationState == .active && !game.isPaused {
            game.startClock()
        }
        startTicking()
        MusicEngine.shared.startIfEnabled(theme: settings.theme)

        // A game that arrives already deadlocked — a restored snapshot —
        // never fires the didDeadlock onChange, so the rescue prompt has
        // to be raised here too. Otherwise the player lands on a board
        // they cannot play and was never offered a way out of.
        if game.didDeadlock && !didConfirmGameOver {
            showDeadlockPrompt = true
        }
        // Last word on whether the board takes touches, so no path into
        // this screen can leave it switched off with nothing on screen
        // to explain why.
        syncScene()
    }

    /// (Re-)arms the HUD tick. Always replaces any existing timer so we
    /// can't leak two timers onto one view.
    private func startTicking() {
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            Task { @MainActor in
                game.now = Date()
            }
        }
    }

    /// Re-syncs the SpriteKit scene with the game and makes sure input
    /// is enabled whenever it should be. Cheap insurance: nothing the
    /// player can do to the window should be able to leave the board
    /// drawing one thing while the game believes another, or leave
    /// touches switched off with no overlay on screen to explain it.
    private func syncScene() {
        scene.syncToLiveState()
        scene.inputEnabled = !game.didWin
            && !game.didDeadlock
            && !game.isPaused
            && !showPause
            && !showDeadlockPrompt
            && !showTutorial
    }

    private func pause() {
        guard !game.didWin, !game.didDeadlock else { return }
        game.isPaused = true
        scene.inputEnabled = false
        withAnimation(.easeOut(duration: 0.15)) { showPause = true }
    }

    private func resumeGame() {
        game.isPaused = false
        scene.inputEnabled = true
        withAnimation(.easeOut(duration: 0.15)) { showPause = false }
    }

    private func restart() {
        // Restart uses the most recent settings (layout could've changed).
        let fresh = GameState(layout: settings.layout, rules: settings.rules)
        game = fresh
        scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
        scene.inputEnabled = true
        winConfettiPlayed = false
        newHighScoreRank = nil
        previousBests = nil
        newAchievements = []
        didRecordResult = false
        showDeadlockPrompt = false
        didConfirmGameOver = false
        PersistenceStore.clearSavedGame()
        withAnimation(.easeOut(duration: 0.15)) { showPause = false }
    }

    private func snapshotToDisk() {
        guard game.shouldPersistSnapshot else { return }
        PersistenceStore.saveGame(game.snapshot())
    }

    /// Player accepted the rescue shuffle from the deadlock prompt.
    /// Applies the shuffle penalty and keeps the game going.
    private func acceptShuffleRescue() {
        let success = game.rescueFromDeadlock()
        if success {
            rescueUnavailable = false
            scene.refreshAfterShuffle(game.board)
            scene.inputEnabled = true
            withAnimation(.easeOut(duration: 0.18)) {
                showDeadlockPrompt = false
            }
        } else {
            // Shouldn't happen — the shuffler relocates tiles onto a
            // solvable subset of the layout when their current positions
            // have no solution. If it ever does, say so and leave the
            // prompt up: ending the game is the player's call, never ours.
            Haptics.shared.deadlock()
            withAnimation(.easeOut(duration: 0.18)) {
                rescueUnavailable = true
            }
        }
    }

    private func recordHighScore() {
        let result = game.result()
        var list = PersistenceStore.loadHighScores()
        // The bookkeeping itself (bests captured *before* the insert,
        // rank, Arcade layouts-cleared count including this game) lives
        // in GameEndRecorder so it can be unit-tested.
        let record = GameEndRecorder.recordHighScore(
            result,
            into: &list,
            achievements: PersistenceStore.loadAchievements()
        )
        previousBests = record.previousBests
        newHighScoreRank = record.rank
        PersistenceStore.saveHighScores(list)
        // Mirror to Game Center if the player is signed in. Routing to
        // the right boards — and size-adjusting Arcade's values so every
        // Arcade layout shares one fair board — is GameCenterID's job.
        GameCenterService.shared.submit(
            result: result,
            arcadeLayoutsCleared: record.arcadeLayoutsCleared
        )
    }

    /// Folds the finished game into the achievement record. Called for
    /// wins *and* dead ends, since streak and games-played counters
    /// should reflect boards that didn't go the player's way too.
    private func recordAchievements() {
        guard !didRecordResult else { return }
        didRecordResult = true
        var progress = PersistenceStore.loadAchievements()
        newAchievements = progress.record(game.result())
        PersistenceStore.saveAchievements(progress)
        // Local record is written first and is authoritative; Game
        // Center is a mirror and no-ops when the player isn't signed in.
        GameCenterService.shared.report(unlocked: newAchievements)
    }
}

private struct ThemedBackground: View {
    let theme: Theme
    var body: some View {
        theme.backgroundGradient.ignoresSafeArea()
    }
}

/// SwiftUI's onChange needs Equatable; Swift tuples aren't.
private func tupleId(of pair: (Int, Int)?) -> Int {
    guard let pair else { return 0 }
    return pair.0 &* 1_000_003 &+ pair.1
}

#Preview {
    NavigationStack { GameView() }
}
