import SwiftUI

struct HUDView: View {
    @Bindable var game: GameState
    /// Stack the stats in a column (wide landscape layout).
    var vertical = false

    var body: some View {
        let layout = vertical
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Stat(label: "Time", value: formattedTime(game.elapsed), accent: .white,
                 id: "hud.time")
            Stat(label: "Score", value: "\(game.score)", accent: .yellow, id: "hud.score")
            Stat(label: "Combo",
                 value: game.combo > 0 ? "x\(game.combo)" : "—",
                 accent: game.combo >= 3 ? .orange : .white,
                 id: "hud.combo")
            Stat(label: "Left", value: "\(game.remainingTiles)", accent: .white,
                 id: "hud.left")
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.black.opacity(0.45))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func formattedTime(_ t: TimeInterval) -> String {
        let s = Int(min(max(0, t.isFinite ? t : 0), 359_999).rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct Stat: View {
    let label: LocalizedStringKey
    let value: String
    let accent: Color
    let id: String

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .textCase(.uppercase)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .tracking(0.8)
            Text(value)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(accent)
                .monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity)
    }
}
