import SwiftUI

/// Bottom action bar — Hint, Undo, Shuffle, Pause.
struct HUDControls: View {
    @Bindable var game: GameState
    let onPause: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ControlButton(
                title: "Hint", systemImage: "lightbulb.fill",
                badge: "-\(ScoreEngine.hintPenalty)", disabled: !canTool,
                id: "control.hint"
            ) {
                Haptics.shared.tileTap()
                _ = game.useHint()
            }
            ControlButton(
                title: "Undo", systemImage: "arrow.uturn.backward",
                badge: "-\(ScoreEngine.undoPenalty)", disabled: !game.canUndo,
                id: "control.undo"
            ) {
                Haptics.shared.tileTap()
                _ = game.useUndo()
            }
            ControlButton(
                title: "Shuffle", systemImage: "shuffle",
                badge: "-\(ScoreEngine.shufflePenalty)", disabled: !canTool,
                id: "control.shuffle"
            ) {
                Haptics.shared.tileTap()
                _ = game.useShuffle()
            }
            ControlButton(
                title: "Pause", systemImage: "pause.fill",
                badge: nil, disabled: game.didWin || game.didDeadlock,
                id: "control.pause"
            ) {
                Haptics.shared.tileTap()
                onPause()
            }
        }
    }

    private var canTool: Bool {
        !game.didWin && !game.didDeadlock
    }
}

private struct ControlButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let badge: String?
    let disabled: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(.red.opacity(0.85))
                }
            }
            .foregroundStyle(disabled ? .white.opacity(0.30) : .white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.black.opacity(0.45))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.white.opacity(0.10), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityIdentifier(id)
    }
}
