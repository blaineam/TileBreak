import SwiftUI

/// Bottom action bar — Hint, Undo, Shuffle, Pause.
struct HUDControls: View {
    @Bindable var game: GameState
    /// Lay the buttons out 2x2 (wide landscape side column) instead of a row.
    var grid = false
    let onPause: () -> Void

    var body: some View {
        let layout = grid
            ? AnyLayout(GridLayout2x2())
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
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

/// Four equal cells in two columns, two rows.
private struct GridLayout2x2: SwiftUI.Layout {
    let spacing: CGFloat = 10
    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 180
        let cellW = (w - spacing) / 2
        let cellH = subviews.map { $0.sizeThatFits(.init(width: cellW, height: nil)).height }.max() ?? 0
        let rows = (subviews.count + 1) / 2
        return CGSize(width: w, height: CGFloat(rows) * cellH + CGFloat(max(0, rows - 1)) * spacing)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) {
        let cellW = (bounds.width - spacing) / 2
        let cellH = subviews.map { $0.sizeThatFits(.init(width: cellW, height: nil)).height }.max() ?? 0
        for (i, sub) in subviews.enumerated() {
            let x = bounds.minX + CGFloat(i % 2) * (cellW + spacing)
            let y = bounds.minY + CGFloat(i / 2) * (cellH + spacing)
            sub.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                      proposal: .init(width: cellW, height: cellH))
        }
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
