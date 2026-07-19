import GameKit
import SwiftUI
import UIKit

/// Game Center integration. Handles silent player authentication on app
/// launch, score submission to global leaderboards, and presenting the
/// native Game Center dashboard / challenge sheet (iOS 26 Challenges).
///
/// Leaderboard IDs (created in App Store Connect via Tools/setup_game_center.sh):
/// - tilebreak.best_score    — highest single-game score
/// - tilebreak.best_time     — fastest single-game clear (lower is better)
/// - tilebreak.best_combo    — highest combo streak achieved
@MainActor
final class GameCenterService: NSObject {
    static let shared = GameCenterService()

    /// The Classic board set. Arcade boards are per-layout and addressed
    /// through ``GameCenterID`` rather than an enum, since they're keyed
    /// by layout rather than being a fixed list.
    ///
    /// These three identifiers predate Arcade, so everything already on
    /// them is a Classic score — reusing them for Classic keeps existing
    /// players' history rather than orphaning it.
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
            // Backfill anything unlocked before sign-in (or unlocked on
            // another device). No-op when nothing is unlocked yet.
            if self.isAuthenticated {
                self.syncAchievements(from: PersistenceStore.loadAchievements())
            }
        }
    }

    // MARK: - Submitting scores

    /// Mirrors a finished game to the leaderboards that apply to it.
    ///
    /// Which boards those are — and what value each one gets, since
    /// Arcade posts size-adjusted numbers rather than raw ones — is
    /// decided by ``GameCenterID/submissions(for:arcadeLayoutsCleared:)``,
    /// so the routing is unit-tested rather than living in this
    /// device-framework-bound file. Silent no-op when the player isn't
    /// signed in; the local high-score table has already been written by
    /// the caller either way.
    ///
    /// `arcadeLayoutsCleared` must already include the game being
    /// submitted, since the caller knows the outcome and this doesn't.
    func submit(result: GameResult, arcadeLayoutsCleared: Int? = nil) {
        guard isAuthenticated else { return }
        let submissions = GameCenterID.submissions(
            for: result, arcadeLayoutsCleared: arcadeLayoutsCleared
        )
        Task {
            for submission in submissions {
                await submitScore(submission.value, toLeaderboardID: submission.id)
            }
        }
    }

    // Note: there is deliberately no `submit(score:timeSeconds:bestCombo:)`
    // convenience any more. It wrote to the three Classic boards
    // unconditionally, so calling it after an Arcade win posted a 48-tile
    // Arcade score to the 144-tile Classic leaderboard — precisely the
    // mixing the per-mode split exists to prevent. Everything now goes
    // through `submit(result:)`, which cannot address the wrong mode's
    // boards because `GameCenterID` derives them from the result itself.

    // MARK: - Achievements

    /// Mirrors newly-unlocked achievements to Game Center.
    ///
    /// ``AchievementStore`` remains the source of truth — it has already
    /// persisted these unlocks locally before this is called, and the
    /// unlock banner is driven from that record, not from here. This only
    /// pushes the same facts to Game Center so they show up on the
    /// player's profile.
    ///
    /// Every achievement Tilebreak reports is all-or-nothing, so
    /// `percentComplete` is always 100: the local rules decide *whether*
    /// something is unlocked, and a partially-complete GKAchievement
    /// would be a second, competing source of truth.
    func report(unlocked achievements: [Achievement]) {
        guard isAuthenticated, !achievements.isEmpty else { return }
        let ids = achievements.map { GameCenterID.achievement($0.id) }
        Task {
            let reports: [GKAchievement] = ids.map { id in
                let achievement = GKAchievement(identifier: id)
                achievement.percentComplete = 100
                // The system unlock banner is Game Center's; ours already
                // showed on the end screen, so suppress the duplicate.
                achievement.showsCompletionBanner = false
                return achievement
            }
            do {
                try await GKAchievement.report(reports)
            } catch {
                lastError = error
            }
        }
    }

    /// Re-reports every locally-unlocked achievement.
    ///
    /// Covers the case that matters most in practice: a player who
    /// unlocked things *before* signing in to Game Center, or who signed
    /// in on a new device. Without this their profile would stay empty
    /// forever, since `report(unlocked:)` only ever fires on the game
    /// that unlocks something. Reporting an already-reported achievement
    /// is a no-op on Apple's side, so this is safe to call on every
    /// successful authentication.
    func syncAchievements(from progress: AchievementProgress) {
        guard isAuthenticated else { return }
        let unlocked = AchievementCatalog.all.filter { progress.isUnlocked($0.id) }
        report(unlocked: unlocked)
    }

    private func submitScore(_ value: Int, to board: LeaderboardID) async {
        await submitScore(value, toLeaderboardID: board.rawValue)
    }

    private func submitScore(_ value: Int, toLeaderboardID id: String) async {
        do {
            try await GKLeaderboard.submitScore(
                value,
                context: 0,
                player: GKLocalPlayer.local,
                leaderboardIDs: [id]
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
    ///
    /// Uses `GKAccessPoint.trigger`, the iOS 26 replacement for the
    /// deprecated `GKGameCenterViewController`; the system handles
    /// presentation and dismissal (no delegate needed).
    func showDashboard() {
        guard isAuthenticated else { return }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    /// Shows the leaderboard sheet focused on one specific board.
    func showLeaderboard(_ board: LeaderboardID) {
        guard isAuthenticated else { return }
        GKAccessPoint.shared.trigger(
            leaderboardID: board.rawValue,
            playerScope: .global,
            timeScope: .allTime
        ) {}
    }

    // MARK: - Challenges

    /// Challenge-definition vendor IDs configured in App Store Connect
    /// (synced from AppStore/gamecenter.json via `rocket gc Tilebreak`).
    enum ChallengeID: String {
        case bestScore = "tilebreak.challenge.best_score"
    }

    /// Starts a Game Center score challenge for this win using the
    /// iOS 26 Challenges system (`GKChallengeDefinition`) — the
    /// replacement for the deprecated `challengeComposeController`.
    /// Flow:
    ///   1. Submit the score so the Best Score leaderboard (which
    ///      backs the challenge) reflects this win.
    ///   2. Load the app's challenge definitions and find the one
    ///      tied to the Best Score leaderboard.
    ///   3. Trigger the system challenge-creation sheet for it —
    ///      the system owns compose, invitees, and duration.
    ///   4. If no definition is available on this environment yet
    ///      (ASC config not propagated) or loading fails, fall back
    ///      to the friends-scope leaderboard so the player at least
    ///      sees standings.
    /// Only meaningful for a Classic win: the challenge definition is
    /// backed by `tilebreak.best_score`, a Classic board, so a challenge
    /// issued from an Arcade game would ask friends to beat a 48-72 tile
    /// score on the 144-tile board. `EndOverlay` therefore only offers
    /// the button after a Classic win, and this guard makes that a
    /// property of the service rather than of one call site.
    func issueChallenge(result: GameResult) {
        guard isAuthenticated, result.mode == .classic else { return }
        Task {
            // 1. Submit the score; challenge attempts score against
            //    the same leaderboard. Routed by mode, so this cannot
            //    write to another mode's boards.
            submit(result: result)
            // 2. Find our Best Score challenge definition. Match by
            //    vendor ID first, then by backing leaderboard as a
            //    belt-and-suspenders fallback.
            do {
                let definitions = try await GKChallengeDefinition.all
                guard let definition = definitions.first(where: {
                    $0.identifier == ChallengeID.bestScore.rawValue
                }) ?? definitions.first(where: {
                    $0.leaderboard?.baseLeaderboardID == LeaderboardID.bestScore.rawValue
                }) else {
                    fallbackToFriendsLeaderboard()
                    return
                }
                // 3. System sheet: pick friends, send the challenge.
                await GKAccessPoint.shared.trigger(
                    challengeDefinitionID: definition.identifier
                )
            } catch {
                lastError = error
                fallbackToFriendsLeaderboard()
            }
        }
    }

    /// Friends-scope Best Score leaderboard. Used as a graceful
    /// fallback when the challenge flow can't complete (e.g. no
    /// challenge definition is live for this build yet). Lets the
    /// player at least see standings.
    private func fallbackToFriendsLeaderboard() {
        GKAccessPoint.shared.trigger(
            leaderboardID: LeaderboardID.bestScore.rawValue,
            playerScope: .friendsOnly,
            timeScope: .allTime
        ) {}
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
