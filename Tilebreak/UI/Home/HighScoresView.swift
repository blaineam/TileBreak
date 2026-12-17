import SwiftUI

struct HighScoresView: View {
    @State private var scores: HighScoreList = PersistenceStore.loadHighScores()
    @State private var selectedMode: GameMode = GameSettings.shared.mode
    @State private var selectedLayout: Layout.ID = GameSettings.shared.activeLayoutId
    @Bindable private var settings = GameSettings.shared

    var body: some View {
        ZStack {
            settings.theme.backgroundGradient.ignoresSafeArea()
            VStack(spacing: 0) {
                // Modes are ranked separately — a 48-tile Arcade clear
                // and a 144-tile Classic clear aren't comparable.
                Picker("Mode", selection: $selectedMode) {
                    ForEach(GameMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("scores.mode")
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .onChange(of: selectedMode) { _, newMode in
                    // Keep the layout picker inside the selected mode.
                    if LayoutCatalog.mode(for: selectedLayout) != newMode {
                        selectedLayout = newMode.layouts.first?.id ?? .garden
                    }
                }

                Picker("Layout", selection: $selectedLayout) {
                    ForEach(selectedMode.layouts, id: \.id) { layout in
                        Text(layout.displayName).tag(layout.id)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("scores.layout")
                .padding(.horizontal, 16)
                .padding(.top, 4)

                let entries = scores.entries(for: selectedLayout)

                if entries.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "trophy")
                            .font(.system(size: 50, weight: .light))
                            .foregroundStyle(.white.opacity(0.35))
                        Text("No scores yet")
                            .accessibilityIdentifier("scores.empty")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                        Text("Clear a board on this layout to set your first high score.")
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(.white.opacity(0.45))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                } else {
                    GeometryReader { proxy in
                        let columns = PlayLayout.isWide(proxy.size) ? 2 : 1
                        ScrollView {
                            LazyVGrid(
                                columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
                                               count: columns),
                                spacing: 8
                            ) {
                                ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                                    ScoreRow(rank: idx + 1, entry: entry)
                                }
                            }
                            .padding(16)
                        }
                    }
                }
            }
        }
        .navigationTitle("High scores")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // The player's active choice may be a `.random` selector,
            // which has no score table of its own — land on a concrete
            // layout of the same mode instead of an empty selection.
            if LayoutCatalog.mode(for: selectedLayout) != selectedMode
                || selectedLayout == selectedMode.randomLayoutId {
                selectedLayout = selectedMode.layouts.first?.id ?? .garden
            }
        }
    }
}

private struct ScoreRow: View {
    let rank: Int
    let entry: HighScoreEntry

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(rankColor)
                    .frame(width: 32, height: 32)
                Text("\(rank)")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.black)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(entry.score)")
                    .accessibilityIdentifier("scores.row.\(rank)")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                HStack(spacing: 10) {
                    Label(formatted(entry.elapsedSeconds), systemImage: "clock.fill")
                    Label("x\(entry.bestCombo)", systemImage: "flame.fill")
                }
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Text(entry.formattedDate ?? "—")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.4))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.black.opacity(0.35))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var rankColor: Color {
        switch rank {
        case 1: return .yellow
        case 2: return Color(white: 0.78)
        case 3: return Color(red: 0.78, green: 0.5, blue: 0.2)
        default: return Color.white.opacity(0.35)
        }
    }

    private func formatted(_ t: TimeInterval) -> String {
        let s = Int(min(max(0, t.isFinite ? t : 0), 359_999).rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

#Preview {
    NavigationStack { HighScoresView() }
}
