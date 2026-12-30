import SwiftUI

/// A silhouette of a layout. With a theme it draws real tiles (face, bevel
/// edge, stroke) in that theme's colours; without, a flat white preview.
struct LayoutThumbnail: View {
    let positions: [Position]
    var theme: Theme? = nil

    var body: some View {
        Canvas { ctx, size in
            guard let maxX = positions.map(\.x).max(), let maxY = positions.map(\.y).max() else { return }
            let cols = CGFloat(maxX + 2), rows = CGFloat(maxY + 2)
            let unit = min(size.width / cols, size.height / rows)
            let ox = (size.width - cols * unit) / 2, oy = (size.height - rows * unit) / 2
            for p in positions.sorted(by: { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }) {
                let inset = unit * 0.08
                let lift = CGFloat(p.z) * unit * 0.12
                let rect = CGRect(x: ox + CGFloat(p.x) * unit + inset - lift,
                                  y: oy + CGFloat(p.y) * unit + inset - lift,
                                  width: unit * 2 - inset * 2, height: unit * 2 - inset * 2)
                let path = Path(roundedRect: rect, cornerRadius: unit * 0.3)
                if let theme {
                    let edge = Path(roundedRect: rect.offsetBy(dx: unit * 0.05, dy: unit * 0.1),
                                    cornerRadius: unit * 0.3)
                    ctx.fill(edge, with: .color(Color(theme.tileBevel)))
                    ctx.fill(path, with: .color(Color(theme.tileFace)))
                    ctx.stroke(path, with: .color(Color(theme.tileStroke)), lineWidth: max(0.5, unit * 0.04))
                    let dot = CGRect(x: rect.midX - unit * 0.22, y: rect.midY - unit * 0.22,
                                     width: unit * 0.44, height: unit * 0.44)
                    ctx.fill(Path(ellipseIn: dot), with: .color(Color(theme.accent).opacity(0.55)))
                } else {
                    let shade = min(1.0, 0.45 + Double(p.z) * 0.12)
                    ctx.fill(path, with: .color(.white.opacity(shade)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
