import SwiftUI

/// Shown when the user pauses the game or the app goes to background.
struct PauseOverlay: View {
    let onResume: () -> Void
    let onRestart: () -> Void
    let onHowToPlay: () -> Void
    let onQuit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.60).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Paused")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("pause.title")
                BigButton(title: "Resume", systemImage: "play.fill",
                          prominent: true, id: "pause.resume", action: onResume)
                BigButton(title: "How to play", systemImage: "questionmark.circle.fill",
                          prominent: false, id: "pause.howTo", action: onHowToPlay)
                BigButton(title: "Restart", systemImage: "arrow.clockwise",
                          prominent: false, id: "pause.restart", action: onRestart)
                BigButton(title: "Quit", systemImage: "xmark",
                          prominent: false, id: "pause.quit", action: onQuit)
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

struct BigButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let prominent: Bool
    /// Accessibility identifier for UI tests; no visual effect.
    var id: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.shared.tileTap()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.system(size: 18, weight: .semibold, design: .rounded))
            .foregroundStyle(prominent ? .black : .white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(prominent
                          ? AnyShapeStyle(LinearGradient(colors: [.yellow, .orange],
                                                        startPoint: .top, endPoint: .bottom))
                          : AnyShapeStyle(Color.white.opacity(0.10)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(prominent ? 0.4 : 0.15), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id ?? "")
    }
}
