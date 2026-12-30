import SwiftUI

struct HomeView: View {
    let hasSavedGame: Bool
    let onNavigate: (HomeDestination) -> Void

    @Bindable private var settings = GameSettings.shared
    @State private var titleAppeared = false
    @State private var paywall: PaywallRequest?
    private let store = CollectionStore.shared

    var body: some View {
        ZStack {
            // Layered theme-aware background.
            settings.theme.backgroundGradient.ignoresSafeArea()

            // Big radial accent from the top — adds depth.
            RadialGradient(
                colors: [settings.theme.accentColor.opacity(0.18), .clear],
                center: UnitPoint(x: 0.5, y: 0.18),
                startRadius: 0, endRadius: 360
            )
            .ignoresSafeArea()
            .blendMode(.plusLighter)

            FloatingMotes(tint: settings.theme.accentColor)
                .ignoresSafeArea()

            // Small resizable windows (iPadOS) can be shorter than the home
            // screen's fixed content — fall back to scrolling instead of
            // clipping.
            ViewThatFits(in: .vertical) {
                homeStack(spaced: true)
                ScrollView(showsIndicators: false) { homeStack(spaced: false) }
            }
        }
        .navigationBarHidden(true)
        .sheet(item: $paywall) { PaywallSheet(focus: $0.focus) }
        .onAppear {
            Haptics.shared.prepare()
            titleAppeared = true
        }
    }

    /// `spaced: true` centers with Spacers (normal full-size layout);
    /// `spaced: false` is the compact scrolling variant where Spacers would
    /// collapse anyway — fixed spacing keeps it tidy.
    private func homeStack(spaced: Bool) -> some View {
        VStack(spacing: 0) {
            if spaced { Spacer(minLength: 32) }
            TitleHero()
                // Compact (scrolling) variant: rein the hero in further so
                // the buttons and footer fit on screen in tiny windows.
                .frame(maxHeight: spaced ? .infinity : 130)
                // The cluster's tile offsets/shadows bleed a little below
                // its layout box — extra gap in compact keeps it off the
                // title.
                .padding(.bottom, spaced ? 8 : 18)
                .padding(.top, spaced ? 0 : 20)
            ShimmerTitle(accent: settings.theme.accentColor)
                .opacity(titleAppeared ? 1 : 0)
                .offset(y: titleAppeared ? 0 : 12)
                .animation(.spring(response: 0.7, dampingFraction: 0.85)
                    .delay(0.2), value: titleAppeared)
            AnimatedTagline()
                .opacity(titleAppeared ? 1 : 0)
                .animation(.easeOut(duration: 0.5).delay(0.4),
                           value: titleAppeared)
            if spaced { Spacer() }
            buttonsBlock
                .padding(.horizontal, 28)
                .padding(.top, spaced ? 0 : 20)
                .opacity(titleAppeared ? 1 : 0)
                .offset(y: titleAppeared ? 0 : 18)
                .animation(.spring(response: 0.7, dampingFraction: 0.85)
                    .delay(0.55), value: titleAppeared)
            FooterPrivacy()
                .padding(.bottom, 22)
                .padding(.top, 14)
                .opacity(titleAppeared ? 1 : 0)
                .animation(.easeOut(duration: 0.5).delay(0.7),
                           value: titleAppeared)
        }
    }

    @ViewBuilder
    private var buttonsBlock: some View {
        VStack(spacing: 12) {
            ModeSwitcher(mode: $settings.mode, accent: settings.theme.accentColor)
            if hasSavedGame {
                BreathingButton(
                    title: "Resume", systemImage: "play.fill",
                    accent: settings.theme.accentColor, id: "home.resume"
                ) {
                    Haptics.shared.tileTap()
                    onNavigate(.game(resume: true))
                }
                Button {
                    Haptics.shared.tileTap()
                    PersistenceStore.clearSavedGame()
                    onNavigate(.game(resume: false))
                } label: {
                    SecondaryLabel(title: "New game",
                                   systemImage: "plus.circle.fill")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.newGame")
            } else {
                BreathingButton(
                    title: "Play", systemImage: "play.fill",
                    accent: settings.theme.accentColor, id: "home.play"
                ) {
                    Haptics.shared.tileTap()
                    onNavigate(.game(resume: false))
                }
            }
            Button {
                Haptics.shared.tileTap()
                onNavigate(.friends)
            } label: {
                SecondaryLabel(title: "Play with friends",
                               systemImage: "person.2.fill")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.friends")
            HStack(spacing: 10) {
                CompactButton(title: "Scores", systemImage: "trophy.fill", id: "home.scores") {
                    if GameCenterService.shared.isAuthenticated {
                        GameCenterService.shared.showDashboard()
                    } else {
                        onNavigate(.highScores)
                    }
                }
                CompactButton(title: "Goals", systemImage: "rosette", id: "home.goals") {
                    onNavigate(.achievements)
                }
                CompactButton(title: "How to", systemImage: "questionmark.circle.fill", id: "home.howTo") {
                    onNavigate(.tutorial(thenStartGame: false))
                }
                CompactButton(title: "Settings", systemImage: "gearshape.fill", id: "home.settings") {
                    onNavigate(.settings)
                }
            }
            if store.showsStore {
                Button {
                    Haptics.shared.tileTap()
                    paywall = .store
                } label: {
                    Label(store.access.fullGame ? "Layout Packs" : "Get the full game",
                          systemImage: store.access.fullGame ? "square.grid.3x3.square" : "lock.open.fill")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.packs")
            }
        }
    }
}

// MARK: - Mode switcher

/// Segmented Classic/Arcade control above the Play button. Modes differ
/// enough in feel (144 tiles vs. 48–72, and separate score tables) that
/// burying the choice in Settings would hide half the game.
private struct ModeSwitcher: View {
    @Binding var mode: GameMode
    let accent: Color

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(GameMode.allCases, id: \.self) { candidate in
                    Button {
                        Haptics.shared.tileTap()
                        withAnimation(.snappy(duration: 0.2)) { mode = candidate }
                    } label: {
                        Label(candidate.displayName, systemImage: candidate.systemImage)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .foregroundStyle(mode == candidate ? .black : .white.opacity(0.75))
                            .background(
                                Capsule().fill(
                                    mode == candidate
                                        ? AnyShapeStyle(accent)
                                        : AnyShapeStyle(.white.opacity(0.10))
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(candidate.displayName) mode")
                    .accessibilityHint(candidate.subtitle)
                    .accessibilityAddTraits(mode == candidate ? [.isSelected] : [])
                    .accessibilityIdentifier("home.mode.\(candidate.rawValue)")
                }
            }
            Text(mode.subtitle)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .transition(.opacity)
                .accessibilityIdentifier("home.mode.subtitle")
        }
    }
}

// MARK: - Title

/// Big gradient title with an animated diagonal shimmer that sweeps
/// across every ~5 seconds.
private struct ShimmerTitle: View {
    let accent: Color
    @State private var shimmerX: CGFloat = -1

    var body: some View {
        Text("Tilebreak")
            .font(.system(size: 56, weight: .heavy, design: .rounded))
            .foregroundStyle(
                LinearGradient(
                    colors: [.yellow, accent, Color(red: 1.0, green: 0.6, blue: 0.2)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .overlay(
                // Diagonal white shimmer wipe.
                GeometryReader { geo in
                    let bandWidth: CGFloat = geo.size.width * 0.30
                    let travel = geo.size.width + bandWidth
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.65), .clear],
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: bandWidth, height: geo.size.height * 1.4)
                    .rotationEffect(.degrees(20))
                    .offset(x: shimmerX * travel - bandWidth / 2)
                }
                .mask(
                    Text("Tilebreak")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                )
                .blendMode(.plusLighter)
                .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(0.55), radius: 8, x: 0, y: 4)
            .shadow(color: accent.opacity(0.35), radius: 20, x: 0, y: 0)
            .onAppear {
                if Self.stillForScreenshots { return }
                withAnimation(.linear(duration: 2.8)
                    .delay(0.8).repeatForever(autoreverses: false)) {
                    shimmerX = 1.0
                }
            }
    }

    /// Debug-only `-TilebreakStillTitle`: the store-screenshot rig parks the
    /// shimmer off the wordmark. A grab taken mid-sweep leaves a white ghost
    /// or knocks letters out of "Tilebreak", and no single capture moment is
    /// reliably between sweeps. Never set in Release builds.
    private static var stillForScreenshots: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-TilebreakStillTitle")
            || UITestMode.isActive
        #else
        false
        #endif
    }
}

/// "Match. Combo. Clear." with a subtle reveal of each word.
private struct AnimatedTagline: View {
    @State private var revealed = false
    private let words = [
        String(localized: "Match."),
        String(localized: "Combo."),
        String(localized: "Clear.")
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(words.enumerated()), id: \.offset) { idx, word in
                Text(word)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.78))
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : 6)
                    .animation(
                        .spring(response: 0.5, dampingFraction: 0.8)
                            .delay(0.55 + Double(idx) * 0.10),
                        value: revealed
                    )
            }
        }
        .onAppear { revealed = true }
    }
}

// MARK: - Buttons

/// Primary CTA with a gentle breathing scale + glow pulse.
private struct BreathingButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let accent: Color
    let id: String
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.system(size: 24, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(
                        colors: [accent, accent.opacity(0.75)],
                        startPoint: .top, endPoint: .bottom
                    ))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
            )
            .shadow(color: accent.opacity(pulse ? 0.75 : 0.35),
                    radius: pulse ? 22 : 12, x: 0, y: 6)
            .scaleEffect(pulse ? 1.025 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .onAppear {
            guard !AppMotion.isParked else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

private struct SecondaryLabel: View {
    let title: LocalizedStringKey
    let systemImage: String
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.system(size: 18, weight: .semibold, design: .rounded))
        .foregroundStyle(.white.opacity(0.9))
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                )
        )
    }
}

private struct CompactButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let id: String
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.shared.tileTap()
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 19, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

private struct FooterPrivacy: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 11, weight: .semibold))
            Text("No ads · No tracking · Plays offline")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .accessibilityIdentifier("home.footer")
        }
        .foregroundStyle(.white.opacity(0.5))
    }
}

#Preview {
    NavigationStack { HomeView(hasSavedGame: false) { _ in } }
}
