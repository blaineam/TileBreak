import SwiftUI

struct EndOverlay: View {
    /// The player's local personal bests as they stood *before* this
    /// game. Local rather than Game Center because these records carry
    /// the date the best was set, which is what lets the end screen say
    /// *when* a record was set and not just what it was. They also work
    /// offline and for players who never sign in to Game Center.
    struct PreviousBests: Equatable {
        var score: HighScoreEntry?
        var time: HighScoreEntry?
        var combo: HighScoreEntry?
    }

    @Bindable var game: GameState
    let newHighScoreRank: Int?
    let previousBests: PreviousBests?
    /// Unlocked by the game that just finished, if any.
    let newAchievements: [Achievement]
    let onPlayAgain: () -> Void
    let onHome: () -> Void

    var isWin: Bool { game.didWin }

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(isWin ? "Cleared!" : "No moves left")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(isWin ? .yellow : .orange)
                    .accessibilityIdentifier("end.title")
                Text(isWin ? "Nicely done." : "Try a shuffle next time.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))

                if let rank = newHighScoreRank, isWin {
                    HighScoreBadge(rank: rank)
                        .padding(.top, 2)
                        .accessibilityIdentifier("end.highScoreBadge")
                }

                VStack(spacing: 8) {
                    StatRow(label: "Score",
                            value: "\(game.score)",
                            best: previousBests?.score.map { "\($0.score)" },
                            bestSetOn: previousBests?.score?.whenDescription,
                            beatBest: previousBests?.score.map { game.score > $0.score } ?? false,
                            id: "end.score")
                    StatRow(label: "Time",
                            value: formatted(game.elapsed),
                            best: previousBests?.time.map { formatted($0.elapsedSeconds) },
                            bestSetOn: previousBests?.time?.whenDescription,
                            beatBest: isWin && (previousBests?.time.map {
                                game.elapsed < $0.elapsedSeconds
                            } ?? false),
                            id: "end.time")
                    StatRow(label: "Best combo",
                            value: "x\(max(1, game.bestCombo))",
                            best: previousBests?.combo.map { "x\($0.bestCombo)" },
                            bestSetOn: previousBests?.combo?.whenDescription,
                            beatBest: previousBests?.combo.map {
                                game.bestCombo > $0.bestCombo
                            } ?? false,
                            id: "end.combo")
                    StatRow(label: "Matches",
                            value: String(localized: "\(game.matches) of \(game.matches + game.remainingTiles / 2)"),
                            best: nil, bestSetOn: nil, beatBest: false,
                            id: "end.matches")
                    if game.undosUsed + game.hintsUsed + game.shufflesUsed > 0 {
                        StatRow(
                            label: "Tools used",
                            value: String(localized: "\(game.hintsUsed)H · \(game.undosUsed)U · \(game.shufflesUsed)S",
                                          comment: "Tools used: hints (H), undos (U), shuffles (S)"),
                            best: nil, bestSetOn: nil, beatBest: false,
                            id: "end.tools"
                        )
                    }
                }
                .padding(.vertical, 6)

                if !newAchievements.isEmpty {
                    UnlockedBanner(achievements: newAchievements)
                        .accessibilityIdentifier("end.unlockedBanner")
                }

                BigButton(title: "Play again",
                          systemImage: "arrow.clockwise.circle.fill",
                          prominent: true, id: "end.playAgain", action: onPlayAgain)
                // Classic only: the challenge definition is backed by the
                // Classic Best Score board, so challenging a friend from
                // an Arcade game would ask them to beat a 48-72 tile
                // score on the 144-tile board.
                if isWin && game.mode == .classic
                    && GameCenterService.shared.isAuthenticated {
                    BigButton(title: "Challenge a friend",
                              systemImage: "person.2.fill",
                              prominent: false, id: "end.challenge") {
                        GameCenterService.shared.issueChallenge(result: game.result())
                    }
                }
                BigButton(title: "Home",
                          systemImage: "house.fill",
                          prominent: false, id: "end.home", action: onHome)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(.white.opacity(0.10), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 32)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    private func formatted(_ t: TimeInterval) -> String {
        let s = Int(min(max(0, t.isFinite ? t : 0), 359_999).rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// Announces achievements unlocked by the game just finished.
private struct UnlockedBanner: View {
    let achievements: [Achievement]

    var body: some View {
        VStack(spacing: 6) {
            Text(achievements.count == 1 ? "Achievement unlocked" : "Achievements unlocked")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
            ForEach(achievements) { achievement in
                HStack(spacing: 8) {
                    Image(systemName: achievement.systemImage)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.yellow)
                    Text(achievement.title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Achievement unlocked: \(achievement.title)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.yellow.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.yellow.opacity(0.35), lineWidth: 1)
                )
        )
    }
}

private struct HighScoreBadge: View {
    let rank: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: rank == 1 ? "trophy.fill" : "rosette")
            Text(rank == 1 ? "New best score!" : "Top \(rank)")
        }
        .font(.system(size: 13, weight: .heavy, design: .rounded))
        .foregroundStyle(.black)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Capsule().fill(LinearGradient(colors: [.yellow, .orange],
                                          startPoint: .top, endPoint: .bottom))
        )
    }
}

private struct StatRow: View {
    let label: LocalizedStringKey
    let value: String
    /// Personal best for this stat, formatted. Nil hides the comparison
    /// (no previous record for this stat yet).
    let best: String?
    /// When that best was set — a locale-formatted date, or "previously"
    /// for a record with no stored date. Never a fabricated date.
    let bestSetOn: String?
    /// True when the current game beat the player's personal best —
    /// the row gets a gold tint so a new record is unmistakable.
    let beatBest: Bool
    /// Accessibility identifier stem for UI tests: `<id>` on the value,
    /// `<id>.best` on the comparison line. No visual effect.
    let id: String

    /// "best 12,340 · Jun 3, 2026" / "new best · was 12,340 (Jun 3, 2026)"
    private var comparisonText: String? {
        guard let best else { return nil }
        if beatBest {
            if let bestSetOn { return String(localized: "new best · was \(best) (\(bestSetOn))") }
            return String(localized: "new best · was \(best)")
        }
        if let bestSetOn { return String(localized: "best \(best) · \(bestSetOn)") }
        return String(localized: "best \(best)")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .textCase(.uppercase)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(beatBest ? Color.yellow : .white)
                    .monospacedDigit()
                    .accessibilityIdentifier(id)
                if let comparisonText {
                    Text(comparisonText)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(beatBest ? Color.yellow.opacity(0.95) : .white.opacity(0.78))
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("\(id).best")
                }
            }
        }
    }
}
