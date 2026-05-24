import SwiftUI
import SpriteKit

struct GameView: View {
    @State private var game: GameState
    @State private var scene: BoardScene
    @State private var tickTimer: Timer?
    @State private var showPause: Bool = false
    @State private var showTutorial: Bool = false
    @State private var winConfettiPlayed: Bool = false
    @State private var newHighScoreRank: Int?
    /// When true we show the deadlock overlay offering a shuffle rescue
    /// instead of ending the game outright. Cleared on shuffle accept.
    @State private var showDeadlockPrompt: Bool = false
    /// True once the user has dismissed the deadlock prompt (chose End
    /// Game) — only then do we show the final EndOverlay.
    @State private var didConfirmGameOver: Bool = false
    @Bindable private var settings = GameSettings.shared
    @Environment(\.scenePhase) private var scenePhase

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
                    onPlayAgain: { restart() },
                    onHome: { onQuit() }
                )
            } else if showDeadlockPrompt {
                DeadlockOverlay(
                    onShuffle: { acceptShuffleRescue() },
                    onEndGame: {
                        didConfirmGameOver = true
                        showDeadlockPrompt = false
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
            tickTimer?.invalidate()
            tickTimer = nil
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                if !game.didWin && !game.didDeadlock {
                    snapshotToDisk()
                    pause()
                }
                MusicEngine.shared.stop()
            } else {
                MusicEngine.shared.startIfEnabled(theme: settings.theme)
            }
        }
        .onChange(of: game.didWin) { _, win in
            if win {
                Haptics.shared.win()
                SoundFX.shared.playWin()
                if !winConfettiPlayed {
                    winConfettiPlayed = true
                    scene.playWinConfetti()
                }
                scene.inputEnabled = false
                recordHighScore()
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
        .onChange(of: settings.themeId) { _, _ in
            scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
            MusicEngine.shared.updateTheme(settings.theme)
        }
        .onChange(of: settings.faceSetId) { _, _ in
            scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
        }
        .onChange(of: settings.layoutId) { _, _ in
            // Layout change is a fresh game by definition — applies live.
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

    private func setup() {
        scene.size = CGSize(width: 390, height: 844)
        scene.scaleMode = .resizeFill
        scene.populate(with: game.board, theme: settings.theme, faceSet: settings.faceSet)
        scene.inputEnabled = true

        scene.onTap = { tileId in
            game.tap(tileId: tileId)
        }
        scene.onMatchScored = { _, _ in
            game.lastAward
        }

        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            Task { @MainActor in
                game.now = Date()
            }
        }
        MusicEngine.shared.startIfEnabled(theme: settings.theme)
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
        showDeadlockPrompt = false
        didConfirmGameOver = false
        PersistenceStore.clearSavedGame()
        withAnimation(.easeOut(duration: 0.15)) { showPause = false }
    }

    private func snapshotToDisk() {
        guard !game.didWin, !game.didDeadlock, game.matches > 0 else { return }
        PersistenceStore.saveGame(game.snapshot())
    }

    /// Player accepted the rescue shuffle from the deadlock prompt.
    /// Applies the shuffle penalty and keeps the game going.
    private func acceptShuffleRescue() {
        let success = game.rescueFromDeadlock()
        if success {
            scene.refreshAfterShuffle(game.board)
            scene.inputEnabled = true
            withAnimation(.easeOut(duration: 0.18)) {
                showDeadlockPrompt = false
            }
        } else {
            // Shouldn't happen — SolvableGenerator guarantees a playable
            // pair — but if it does, end the game cleanly.
            didConfirmGameOver = true
            showDeadlockPrompt = false
        }
    }

    private func recordHighScore() {
        let entry = HighScoreEntry(
            layoutId: game.layoutId,
            score: game.score,
            elapsedSeconds: game.elapsed,
            bestCombo: max(1, game.bestCombo),
            matches: game.matches
        )
        var list = PersistenceStore.loadHighScores()
        newHighScoreRank = list.insert(entry)
        PersistenceStore.saveHighScores(list)
        // Mirror to Game Center if the player is signed in.
        GameCenterService.shared.submit(
            score: game.score,
            timeSeconds: game.elapsed,
            bestCombo: max(1, game.bestCombo)
        )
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
