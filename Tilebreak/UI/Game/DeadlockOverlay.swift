import SwiftUI

/// Shown when no matching pair of free tiles remains. Offers the player
/// a rescue: take the standard shuffle penalty and keep playing, or quit
/// out to the end-of-game screen.
struct DeadlockOverlay: View {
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
                Text("Shuffle the remaining tiles to keep playing. Costs \(ScoreEngine.shufflePenalty) points like the regular Shuffle action.")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                BigButton(
                    title: "Shuffle and continue",
                    systemImage: "shuffle",
                    prominent: true,
                    action: onShuffle
                )
                BigButton(
                    title: "End game",
                    systemImage: "flag.fill",
                    prominent: false,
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
