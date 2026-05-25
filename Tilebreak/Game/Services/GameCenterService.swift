import GameKit
import SwiftUI
import UIKit

/// Game Center integration. Handles silent player authentication on app
/// launch, score submission to global leaderboards, and presenting the
/// native Game Center dashboard / challenge composer.
///
/// Leaderboard IDs (created in App Store Connect via Tools/setup_game_center.sh):
/// - tilebreak.best_score    — highest single-game score
/// - tilebreak.best_time     — fastest single-game clear (lower is better)
/// - tilebreak.best_combo    — highest combo streak achieved
@MainActor
final class GameCenterService: NSObject {
    static let shared = GameCenterService()

    enum LeaderboardID: String, CaseIterable {
        case bestScore = "tilebreak.best_score"
        case bestTime  = "tilebreak.best_time"
        case bestCombo = "tilebreak.best_combo"
    }

    /// True once the local player is signed in to Game Center.
    private(set) var isAuthenticated = false
    private(set) var lastError: Error?

    private override init() { super.init() }

    /// Kicks off the silent auth flow. Apple's docs require this to be
    /// installed as early as possible in the app lifecycle. If sign-in
    /// fails (player declined, signed out, etc.) we just stay offline —
    /// scores still record locally.
    func authenticate() {
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            guard let self else { return }
            if let viewController {
                // The system wants to show the Game Center sign-in UI.
                Self.present(viewController)
                return
            }
            if let error {
                self.lastError = error
                self.isAuthenticated = false
                return
            }
            self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
        }
    }

    // MARK: - Submitting scores

    /// Submits a completed game's stats to all three global leaderboards.
    /// Silent no-op if the player isn't authenticated.
    func submit(score: Int, timeSeconds: TimeInterval, bestCombo: Int) {
        guard isAuthenticated else { return }
        Task { [score, timeSeconds, bestCombo] in
            await submitScore(score, to: .bestScore)
            // Time leaderboard uses centiseconds (Apple convention for
            // sub-second precision in leaderboards configured as "elapsed
            // time"). Lower-is-better is configured in App Store Connect.
            let centiseconds = max(0, Int(timeSeconds * 100))
            await submitScore(centiseconds, to: .bestTime)
            await submitScore(bestCombo, to: .bestCombo)
        }
    }

    private func submitScore(_ value: Int, to board: LeaderboardID) async {
        do {
            try await GKLeaderboard.submitScore(
                value,
                context: 0,
                player: GKLocalPlayer.local,
                leaderboardIDs: [board.rawValue]
            )
        } catch {
            lastError = error
        }
    }

    // MARK: - Personal bests

    /// Snapshot of the local player's best across all three leaderboards.
    /// Fields are nil when the leaderboard has no entry for this player
    /// yet (fresh install) or when GC is unauthenticated.
    struct PlayerBests: Sendable {
        let bestScore: Int?
        /// Stored in centiseconds on the leaderboard; we return seconds
        /// here so the end screen can format with the same helper it
        /// uses for the live game time.
        let bestTimeSeconds: TimeInterval?
        let bestCombo: Int?
    }

    /// Loads the local player's best on all three leaderboards in
    /// parallel. Returns nil if GC is unauthenticated. Used by the
    /// end-of-game overlay to show "your best" alongside each stat.
    func loadPlayerBests() async -> PlayerBests? {
        guard isAuthenticated else { return nil }
        async let score = bestScore(for: .bestScore)
        async let timeCenti = bestScore(for: .bestTime)
        async let combo = bestScore(for: .bestCombo)
        let (s, t, c) = await (score, timeCenti, combo)
        return PlayerBests(
            bestScore: s,
            bestTimeSeconds: t.map { TimeInterval($0) / 100.0 },
            bestCombo: c
        )
    }

    /// Loads the integer score from the local player's entry on one
    /// leaderboard. Returns the raw Int rather than the Entry struct
    /// so we don't have to ship a non-Sendable GameKit type across
    /// actor boundaries.
    private func bestScore(for board: LeaderboardID) async -> Int? {
        do {
            let boards = try await GKLeaderboard.loadLeaderboards(IDs: [board.rawValue])
            guard let leaderboard = boards.first else { return nil }
            let (entry, _) = try await leaderboard.loadEntries(
                for: [GKLocalPlayer.local], timeScope: .allTime
            )
            return entry?.score
        } catch {
            lastError = error
            return nil
        }
    }

    // MARK: - Presenting the native dashboard

    /// Shows the system Game Center sheet — leaderboards, achievements,
    /// the player's profile, friends.
    func showDashboard() {
        guard isAuthenticated else { return }
        let vc = GKGameCenterViewController(state: .leaderboards)
        vc.gameCenterDelegate = self
        Self.present(vc)
    }

    /// Shows the leaderboard sheet focused on one specific board.
    func showLeaderboard(_ board: LeaderboardID) {
        guard isAuthenticated else { return }
        let vc = GKGameCenterViewController(
            leaderboardID: board.rawValue,
            playerScope: .global,
            timeScope: .allTime
        )
        vc.gameCenterDelegate = self
        Self.present(vc)
    }

    // MARK: - Challenges

    /// Sends a real Game Center score challenge for this win. Friend
    /// receives an in-game notification + banner in their Game Center
    /// tied to the actual leaderboard entry. Flow:
    ///   1. Submit the score to the Best Score leaderboard.
    ///   2. Wait briefly for Apple's servers to materialize the entry.
    ///   3. Reload the player's local entry on that leaderboard.
    ///   4. Present `challengeComposeController` from that entry —
    ///      the deprecated-but-still-functional API. The modern
    ///      replacement (an async overload) has the same behavior.
    ///   5. On any failure, fall back to the friends-scope
    ///      leaderboard so the player at least sees standings.
    func issueChallenge(score: Int, timeSeconds: TimeInterval, bestCombo: Int) {
        guard isAuthenticated else { return }
        let message = "Beat my Tilebreak score: \(score) in \(formattedTime(timeSeconds))!"
        Task {
            // 1. Submit the score so the leaderboard has an entry
            //    to attach the challenge to.
            submit(score: score, timeSeconds: timeSeconds, bestCombo: bestCombo)
            // 2. Apple's score-write isn't instantaneous on the
            //    leaderboard read side; a brief settle helps the
            //    subsequent loadEntries see the new value.
            try? await Task.sleep(for: .seconds(1.0))
            // 3. Reload the local player's entry.
            do {
                let boards = try await GKLeaderboard.loadLeaderboards(
                    IDs: [LeaderboardID.bestScore.rawValue]
                )
                guard let leaderboard = boards.first else {
                    fallbackToFriendsLeaderboard()
                    return
                }
                let (localEntry, _) = try await leaderboard.loadEntries(
                    for: [GKLocalPlayer.local], timeScope: .allTime
                )
                guard let entry = localEntry else {
                    fallbackToFriendsLeaderboard()
                    return
                }
                presentChallengeComposer(for: entry, message: message)
            } catch {
                lastError = error
                fallbackToFriendsLeaderboard()
            }
        }
    }

    /// Wraps the still-functional callback-style composer call. The
    /// async overload exists but produces type-inference ambiguity
    /// at the call site; this signature is unambiguous.
    private func presentChallengeComposer(for entry: GKLeaderboard.Entry,
                                          message: String) {
        let composer = entry.challengeComposeController(
            withMessage: message,
            players: nil,
            completion: { vc, _, _ in
                vc.dismiss(animated: true)
            }
        )
        Self.present(composer)
    }

    /// Friends-scope Best Score leaderboard. Used as a graceful
    /// fallback when the challenge flow can't complete (e.g. the
    /// player's leaderboard entry hasn't materialized yet, or
    /// loadEntries failed). Lets the player at least see standings.
    private func fallbackToFriendsLeaderboard() {
        let vc = GKGameCenterViewController(
            leaderboardID: LeaderboardID.bestScore.rawValue,
            playerScope: .friendsOnly,
            timeScope: .allTime
        )
        vc.gameCenterDelegate = self
        Self.present(vc)
    }

    private func formattedTime(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: - Presentation helper

    private static func present(_ vc: UIViewController) {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow),
              let root = window.rootViewController
        else { return }
        // Walk up to the topmost presented view controller.
        var top = root
        while let presented = top.presentedViewController { top = presented }
        top.present(vc, animated: true)
    }
}

extension GameCenterService: GKGameCenterControllerDelegate {
    nonisolated func gameCenterViewControllerDidFinish(
        _ gameCenterViewController: GKGameCenterViewController
    ) {
        Task { @MainActor in
            gameCenterViewController.dismiss(animated: true)
        }
    }
}
