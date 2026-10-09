import SwiftUI

/// Drifting particle field for the title screen.
///
/// Uses a single ``TimelineView`` + ``Canvas`` so all 24 motes are drawn
/// in one pass — cheap to render and respects the device's preferred
/// refresh rate via `.animation`.
struct FloatingMotes: View {
    let tint: Color
    var count: Int = 24

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: AppMotion.isParked)) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSinceReferenceDate
                for i in 0..<count {
                    let mote = Mote.deterministic(seed: i, in: size)
                    let phase = (t * mote.speed + mote.phaseOffset)
                        .truncatingRemainder(dividingBy: 1.0)
                    // Sweep from below the screen to above it.
                    let yProgress = 1.0 - phase
                    let y = size.height * 1.05 - yProgress * size.height * 1.15
                    let x = mote.baseX + sin(t * mote.driftRate + mote.phaseOffset * 6.28)
                        * mote.driftAmp
                    let alpha: Double = sin(.pi * phase) * mote.maxAlpha
                    let radius = mote.radius * (0.85 + 0.3 * sin(t * 2 + mote.phaseOffset * 6))
                    let rect = CGRect(x: x - radius, y: y - radius,
                                      width: radius * 2, height: radius * 2)
                    ctx.opacity = alpha
                    ctx.fill(Circle().path(in: rect),
                             with: .color(tint))
                    // Soft glow halo.
                    ctx.opacity = alpha * 0.45
                    let glowRect = rect.insetBy(dx: -radius * 1.6, dy: -radius * 1.6)
                    ctx.fill(Circle().path(in: glowRect),
                             with: .color(tint.opacity(0.6)))
                }
                ctx.opacity = 1
            }
        }
        .allowsHitTesting(false)
        .blendMode(.plusLighter)
    }
}

/// One drifting particle. Stable across frames because all fields are
/// derived from a seed.
private struct Mote {
    let baseX: CGFloat
    let radius: CGFloat
    let speed: Double         // cycles per second
    let driftRate: Double     // horizontal wobble freq
    let driftAmp: CGFloat     // horizontal wobble amp
    let phaseOffset: Double
    let maxAlpha: Double

    static func deterministic(seed: Int, in size: CGSize) -> Mote {
        var rng = SeededRNG(seed: UInt64(seed) &* 0x9E37_79B9_7F4A_7C15)
        return Mote(
            baseX: CGFloat(rng.nextDouble()) * size.width,
            radius: CGFloat(rng.nextDouble(in: 1.2...3.4)),
            speed: rng.nextDouble(in: 0.02...0.05),
            driftRate: rng.nextDouble(in: 0.2...0.6),
            driftAmp: CGFloat(rng.nextDouble(in: 12...28)),
            phaseOffset: rng.nextDouble(),
            maxAlpha: rng.nextDouble(in: 0.18...0.55)
        )
    }
}

private struct SeededRNG {
    var state: UInt64
    init(seed: UInt64) { self.state = seed == 0 ? 1 : seed }
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
    mutating func nextDouble() -> Double {
        Double(next() & 0xFFFF_FFFF) / Double(UInt32.max)
    }
    mutating func nextDouble(in range: ClosedRange<Double>) -> Double {
        let u = nextDouble()
        return range.lowerBound + u * (range.upperBound - range.lowerBound)
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        FloatingMotes(tint: .yellow)
    }
}
