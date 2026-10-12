import SwiftUI

/// Gallery of every achievement, locked and unlocked. Locked ones show
/// their goal rather than being hidden — knowing what's available is
/// half of what makes them worth chasing.
struct AchievementsView: View {
    @State private var progress: AchievementProgress = PersistenceStore.loadAchievements()
    @Bindable private var settings = GameSettings.shared

    private var unlockedCount: Int { progress.unlockedCount }
    private var totalCount: Int { AchievementCatalog.all.count }

    var body: some View {
        ZStack {
            settings.theme.backgroundGradient.ignoresSafeArea()
            GeometryReader { proxy in
                // Wide landscape canvases (Duo inner panel, iPad sideways)
                // get two columns of rows; everything else is the single
                // column it always was.
                let columns = PlayLayout.isWide(proxy.size) ? 2 : 1
                ScrollView {
                    VStack(spacing: 10) {
                        ProgressHeader(unlocked: unlockedCount, total: totalCount,
                                       accent: settings.theme.accentColor)
                            .padding(.bottom, 4)

                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top),
                                           count: columns),
                            spacing: 10
                        ) {
                            ForEach(AchievementCatalog.all) { achievement in
                                AchievementRow(
                                    achievement: achievement,
                                    unlockedOn: progress.unlockDate(achievement.id)
                                )
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { progress = PersistenceStore.loadAchievements() }
    }
}

private struct ProgressHeader: View {
    let unlocked: Int
    let total: Int
    let accent: Color

    var body: some View {
        VStack(spacing: 8) {
            Text("\(unlocked) of \(total)")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .monospacedDigit()
            ProgressView(value: Double(unlocked), total: Double(max(1, total)))
                .tint(accent)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.black.opacity(0.35))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(unlocked) of \(total) achievements unlocked")
        .accessibilityIdentifier("achievements.progress")
    }
}

private struct AchievementRow: View {
    let achievement: Achievement
    let unlockedOn: Date?

    private var isUnlocked: Bool { unlockedOn != nil }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(isUnlocked ? Color.yellow : Color.white.opacity(0.12))
                    .frame(width: 38, height: 38)
                Image(systemName: isUnlocked ? achievement.systemImage : "lock.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(isUnlocked ? .black : .white.opacity(0.45))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(achievement.title)
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(isUnlocked ? .white : .white.opacity(0.6))
                    if let mode = achievement.mode {
                        Text(mode.displayName.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(0.6)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(.white.opacity(0.12)))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                Text(achievement.detail)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(isUnlocked ? 0.65 : 0.45))
                    .fixedSize(horizontal: false, vertical: true)
                if let unlockedOn {
                    Text("Unlocked \(unlockedOn.formatted(date: .abbreviated, time: .omitted))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(.yellow.opacity(0.85))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.black.opacity(isUnlocked ? 0.35 : 0.20))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isUnlocked ? .yellow.opacity(0.25) : .white.opacity(0.06),
                            lineWidth: 1
                        )
                )
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            "\(achievement.title). \(achievement.detail) "
            + (isUnlocked ? String(localized: "Unlocked.") : String(localized: "Locked."))
        )
        .accessibilityIdentifier("achievement.\(achievement.id.rawValue)")
    }
}

#Preview {
    NavigationStack { AchievementsView() }
}
