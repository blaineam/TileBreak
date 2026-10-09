import SwiftUI

/// Six-step "how to play" walkthrough. Self-contained, doesn't touch the
/// real board. Big illustrations + plain language. Skippable.
struct TutorialView: View {
    @State private var step: Int = 0
    @Bindable private var settings = GameSettings.shared
    let onFinish: () -> Void

    private var steps: [TutorialStep] {
        [
            TutorialStep(
                icon: "rectangle.stack.fill",
                title: "Welcome to Tilebreak",
                body: "Clear the board by matching pairs of tiles. The faster you clear, the higher your score.",
                illustration: .stacked
            ),
            TutorialStep(
                icon: "hand.tap.fill",
                title: "Tap to match",
                body: "Tap any two matching tiles to remove them. Most tiles need to look exactly the same.",
                illustration: .pair(matched: true)
            ),
            TutorialStep(
                icon: "arrow.left.and.right",
                title: "Only free tiles",
                body: "A tile is free if nothing is on top of it AND its left or right side is open. Covered or blocked tiles can't be tapped.",
                illustration: .freeTile
            ),
            TutorialStep(
                icon: "flame.fill",
                title: "Build combos",
                body: "Each match in a row builds a combo. Higher combos multiply your score — up to 5×. An invalid tap breaks the streak.",
                illustration: .combo
            ),
            TutorialStep(
                icon: "leaf.fill",
                title: "Flowers and seasons",
                body: "When playing American rules, any flower matches any other flower, and any season matches any season. You can switch this off in Settings.",
                illustration: .specials
            ),
            TutorialStep(
                icon: "wrench.adjustable.fill",
                title: "Tools cost score",
                body: "Stuck? Use Hint (-\(ScoreEngine.hintPenalty)), Shuffle (-\(ScoreEngine.shufflePenalty)), or Undo (-\(ScoreEngine.undoPenalty)). The smaller the cost, the more you can spam it.",
                illustration: .tools
            )
        ]
    }

    var body: some View {
        ZStack {
            BackgroundView()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip") {
                        Haptics.shared.tileTap()
                        finish()
                    }
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .accessibilityIdentifier("tutorial.skip")
                }
                Spacer(minLength: 12)
                ZStack {
                    ForEach(Array(steps.enumerated()), id: \.offset) { idx, s in
                        if idx == step {
                            StepContent(step: s, theme: settings.theme)
                                .transition(.asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)
                                ))
                        }
                    }
                }
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: step)
                Spacer()
                ProgressDots(count: steps.count, current: step)
                    .padding(.bottom, 16)
                Button {
                    Haptics.shared.tileTap()
                    advance()
                } label: {
                    HStack {
                        Text(step == steps.count - 1 ? "Start playing" : "Next")
                        Image(systemName: step == steps.count - 1 ? "play.fill" : "arrow.right")
                    }
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [.yellow, .orange],
                                                 startPoint: .top, endPoint: .bottom))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tutorial.next")
                .padding(.horizontal, 28)
                .padding(.bottom, 36)
            }
        }
        .navigationBarHidden(true)
    }

    private func advance() {
        if step >= steps.count - 1 {
            finish()
        } else {
            step += 1
        }
    }

    private func finish() {
        GameSettings.shared.hasSeenTutorial = true
        onFinish()
    }
}

private struct StepContent: View {
    let step: TutorialStep
    let theme: Theme
    // Size class, not device idiom — an iPad window resized small reports
    // .compact and gets the iPhone-tuned sizes; idiom would stay "pad" and
    // overflow the window.
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        VStack(spacing: 22) {
            TutorialIllustration(kind: step.illustration, theme: theme)
                .frame(height: hSize == .regular ? 260 : 200)
                .padding(.horizontal, 32)
            VStack(spacing: 10) {
                Image(systemName: step.icon)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.yellow)
                Text(step.title)
                    .accessibilityIdentifier("tutorial.title")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text(step.body)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
        }
    }
}

private struct ProgressDots: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Color.yellow : Color.white.opacity(0.25))
                    .frame(width: i == current ? 22 : 8, height: 8)
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: current)
            }
        }
    }
}

// MARK: - Step model

private struct TutorialStep {
    let icon: String
    let title: LocalizedStringKey
    let body: LocalizedStringKey
    let illustration: TutorialIllustration.Kind
}

/// Small inline illustrations drawn entirely in SwiftUI so we don't
/// ship any images. Theme-aware — uses the active tile face/background
/// colors so the previews don't disappear into a dark theme.
struct TutorialIllustration: View {
    enum Kind { case stacked, pair(matched: Bool), freeTile, combo, specials, tools }
    let kind: Kind
    let theme: Theme

    var body: some View {
        switch kind {
        case .stacked: stackedView
        case .pair(let matched): pairView(matched: matched)
        case .freeTile: freeView
        case .combo: comboView
        case .specials: specialsView
        case .tools: toolsView
        }
    }

    private var stackedView: some View {
        let sampleTiles = [
            Tile(id: 0, suit: .bamboo, rank: 5),
            Tile(id: 1, suit: .dots, rank: 3),
            Tile(id: 2, suit: .characters, rank: 1)
        ]
        return ZStack {
            ForEach(Array(sampleTiles.enumerated()), id: \.offset) { idx, tile in
                MiniTile(tile: tile, theme: theme)
                    .offset(x: CGFloat(idx - 1) * 50, y: -CGFloat(idx) * 8)
            }
        }
    }

    private func pairView(matched: Bool) -> some View {
        let sample = Tile(id: 0, suit: .dots, rank: 5)
        return HStack(spacing: 32) {
            MiniTile(tile: sample, theme: theme, glow: matched)
            Image(systemName: matched ? "checkmark.circle.fill" : "arrow.left.and.right")
                .font(.system(size: 28))
                .foregroundStyle(matched ? .yellow : .white.opacity(0.6))
            MiniTile(tile: sample, theme: theme, glow: matched)
        }
    }

    /// Three tiles in a row. The outer two are FREE (each has an open
    /// side) — the middle tile is blocked because both its sides are
    /// touched by neighbors.
    private var freeView: some View {
        HStack(spacing: -6) {
            MiniTile(
                tile: Tile(id: 0, suit: .winds, rank: 1),
                theme: theme,
                glow: true,
                label: "Free"
            )
            MiniTile(
                tile: Tile(id: 1, suit: .characters, rank: 4),
                theme: theme,
                dimmed: true,
                label: "Blocked"
            )
            MiniTile(
                tile: Tile(id: 2, suit: .dots, rank: 7),
                theme: theme,
                glow: true,
                label: "Free"
            )
        }
    }

    private var comboView: some View {
        let samples = [
            Tile(id: 0, suit: .bamboo, rank: 1),
            Tile(id: 1, suit: .bamboo, rank: 3),
            Tile(id: 2, suit: .bamboo, rank: 5)
        ]
        return HStack(spacing: 10) {
            ForEach(Array(samples.enumerated()), id: \.offset) { _, tile in
                MiniTile(tile: tile, theme: theme, glow: true)
            }
            Text("x3")
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundStyle(.orange)
                .shadow(color: .orange.opacity(0.6), radius: 8)
        }
    }

    private var specialsView: some View {
        HStack(spacing: 12) {
            MiniTile(
                tile: Tile(id: 0, suit: .flowers, rank: 1),
                theme: theme, glow: true, label: "Flower"
            )
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 22))
                .foregroundStyle(.white.opacity(0.5))
            MiniTile(
                tile: Tile(id: 1, suit: .flowers, rank: 4),
                theme: theme, glow: true, label: "Flower"
            )
        }
    }

    private var toolsView: some View {
        HStack(spacing: 14) {
            ToolBadge(icon: "lightbulb.fill", label: "Hint",
                      cost: "-\(ScoreEngine.hintPenalty)")
            ToolBadge(icon: "arrow.uturn.backward", label: "Undo",
                      cost: "-\(ScoreEngine.undoPenalty)")
            ToolBadge(icon: "shuffle", label: "Shuffle",
                      cost: "-\(ScoreEngine.shufflePenalty)")
        }
    }
}

/// Theme-aware tile used in the tutorial illustrations. Renders via
/// ``ClassicTileRenderer`` so the face matches the active visual style.
/// Sized larger on iPad so the illustration fills the bigger screen.
private struct MiniTile: View {
    let tile: Tile
    let theme: Theme
    var glow: Bool = false
    var dimmed: Bool = false
    var label: LocalizedStringKey? = nil

    // Size class, not device idiom — small iPadOS windows are .compact and
    // need the iPhone-tuned tile sizes or a row of tiles overflows the
    // window edges.
    @Environment(\.horizontalSizeClass) private var hSize

    private var sizing: (width: CGFloat, height: CGFloat, glyph: CGFloat, glyphH: CGFloat) {
        hSize == .regular
            ? (width: 110, height: 142, glyph: 80, glyphH: 110)
            : (width: 78, height: 100, glyph: 56, glyphH: 76)
    }

    var body: some View {
        let accent = glow ? Color.yellow : Color.white.opacity(0.4)
        let s = sizing
        let corner: CGFloat = 12
        let bevel = s.height * 0.10
        VStack(spacing: 4) {
            ZStack(alignment: .top) {
                // Chamfered side wall — matches the in-game tile so
                // tutorial previews read like real tiles, not flat
                // chips floating against the background.
                TileSideShape(depth: bevel, corner: corner)
                    .fill(Color(theme.tileBevel))
                    .frame(width: s.width + bevel * TileSideShape.dxRatio,
                           height: s.height + bevel)
                    .offset(x: bevel * TileSideShape.dxRatio / 2)
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color(theme.tileFace))
                        .frame(width: s.width, height: s.height)
                        .overlay(
                            RoundedRectangle(cornerRadius: corner, style: .continuous)
                                .strokeBorder(accent.opacity(glow ? 1 : 0.5),
                                              lineWidth: glow ? 2.5 : 1)
                        )
                        .shadow(color: glow ? accent.opacity(0.6) : .black.opacity(0.4),
                                radius: glow ? 10 : 4, x: 0, y: 3)
                    Image(uiImage: ClassicTileRenderer.image(
                        for: tile, height: s.glyphH * 1.1, theme: theme
                    ))
                    .interpolation(.high)
                    .resizable()
                    .scaledToFit()
                    .frame(width: s.glyph, height: s.glyphH)
                    .opacity(dimmed ? 0.45 : 1.0)
                }
                .frame(width: s.width, height: s.height)
            }
            .frame(width: s.width + bevel * TileSideShape.dxRatio,
                   height: s.height + bevel)
            if let label {
                Text(label)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
            }
        }
    }
}

private struct ToolBadge: View {
    let icon: String
    let label: LocalizedStringKey
    let cost: String
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.10))
                )
            Text(label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text(cost)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.red.opacity(0.85))
        }
    }
}

#Preview { TutorialView(onFinish: { }) }
