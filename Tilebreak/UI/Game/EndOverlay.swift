import SwiftUI

struct EndOverlay: View {
    @Bindable var game: GameState
    let newHighScoreRank: Int?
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
                Text(isWin ? "Nicely done." : "Try a shuffle next time.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))

                if let rank = newHighScoreRank, isWin {
                    HighScoreBadge(rank: rank)
                        .padding(.top, 2)
                }

                VStack(spacing: 8) {
                    StatRow(label: "Score", value: "\(game.score)")
                    StatRow(label: "Time", value: formatted(game.elapsed))
                    StatRow(label: "Best combo", value: "x\(max(1, game.bestCombo))")
                    StatRow(label: "Matches",
                            value: "\(game.matches) of \(game.matches + game.remainingTiles / 2)")
                    if game.undosUsed + game.hintsUsed + game.shufflesUsed > 0 {
                        StatRow(
                            label: "Tools used",
                            value: "\(game.hintsUsed)H · \(game.undosUsed)U · \(game.shufflesUsed)S"
                        )
                    }
                }
                .padding(.vertical, 6)

                BigButton(title: "Play again",
                          systemImage: "arrow.clockwise.circle.fill",
                          prominent: true, action: onPlayAgain)
                if isWin && GameCenterService.shared.isAuthenticated {
                    BigButton(title: "Challenge a friend",
                              systemImage: "person.2.fill",
                              prominent: false) {
                        GameCenterService.shared.issueChallenge(
                            score: game.score,
                            timeSeconds: game.elapsed,
                            bestCombo: game.bestCombo
                        )
                    }
                }
                BigButton(title: "Home",
                          systemImage: "house.fill",
                          prominent: false, action: onHome)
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
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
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
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(.white.opacity(0.55))
            Spacer()
            Text(value)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
        }
    }
}
