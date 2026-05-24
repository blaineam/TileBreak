import SwiftUI

/// Procedural backdrop — slow radial gradient + subtle noise pattern.
/// Phase 1 ships a single dark theme; per-theme variants land in Phase 3.
struct BackgroundView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.07, blue: 0.10),
                    Color(red: 0.08, green: 0.13, blue: 0.16),
                    Color(red: 0.04, green: 0.06, blue: 0.08)
                ],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(
                colors: [Color.yellow.opacity(0.10), .clear],
                center: .top, startRadius: 0, endRadius: 320
            )
            .blendMode(.plusLighter)
        }
        .ignoresSafeArea()
    }
}

#Preview { BackgroundView() }
