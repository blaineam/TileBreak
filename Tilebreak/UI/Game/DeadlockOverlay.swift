import SwiftUI

/// Shown when no matching pair of free tiles remains. Offers the player
/// a rescue: take the standard shuffle penalty and keep playing, or quit
/// out to the end-of-game screen.
struct DeadlockOverlay: View {
    /// True when a rescue shuffle was attempted and could not produce a
    /// playable board. The shuffle stays offered — it just explains that
    /// it didn't take, instead of the game ending itself.
    var rescueUnavailable: Bool = false
    let onShuffle: () -> Void
    let onEndGame: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.orange)
                Text("No moves left")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("deadlock.title")
                Text(rescueUnavailable
                     ? "That shuffle couldn't find a playable arrangement, so it cost you nothing. Try again, or end the game here."
                     : "Shuffle the remaining tiles to keep playing. Costs \(ScoreEngine.shufflePenalty) points like the regular Shuffle action.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .accessibilityIdentifier(rescueUnavailable
                                             ? "deadlock.unavailable" : "deadlock.message")

                BigButton(
                    title: rescueUnavailable ? "Try shuffling again" : "Shuffle and continue",
                    systemImage: "shuffle",
                    prominent: true,
                    id: "deadlock.shuffle",
                    action: onShuffle
                )
                BigButton(
                    title: "End game",
                    systemImage: "flag.fill",
                    prominent: false,
                    id: "deadlock.endGame",
                    action: onEndGame
                )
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
        .transition(.opacity)
    }
}
