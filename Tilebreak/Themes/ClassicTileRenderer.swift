import UIKit
import CoreGraphics

/// Renders the inside of a classic Mahjong tile as a UIImage with a
/// transparent background — no tile rectangle of its own, so it composites
/// cleanly onto whatever face our ``TileNode`` draws.
///
/// The unicode mahjong glyphs (🀐, 🀙, 🀇, …) come bundled with the
/// tile rectangle baked in, which double-tiles the face. By drawing the
/// inner content procedurally we get pixel-perfect scaling and proper
/// alignment with whatever theme is selected.
enum ClassicTileRenderer {

    /// Cached so repeat tiles of the same identity don't re-render.
    /// NSCache is internally thread-safe and the cache itself is owned by
    /// a `static let`, so this is safe but the compiler can't prove it.
    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()
    // NSLock is Sendable, so no isolation annotation is needed.
    private static let lock = NSLock()

    static func image(for tile: Tile, height: CGFloat,
                      theme: Theme = ThemeCatalog.ivory) -> UIImage {
        // Snap to a small set of resolutions so we don't blow up the cache.
        let snapped = CGFloat((Int(height) + 4) / 8 * 8)  // rounded to 8pt
        let key = "\(theme.id.rawValue)-\(tile.suit.rawValue)-\(tile.rank)-\(Int(snapped))" as NSString
        lock.lock()
        if let cached = cache.object(forKey: key) {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let img = render(tile: tile, height: snapped, theme: theme)
        lock.lock()
        cache.setObject(img, forKey: key)
        lock.unlock()
        return img
    }

    /// Per-suit color palette adjusted for the active theme's face
    /// brightness. Dark tile faces (Midnight, Cyber) get brighter,
    /// lifted glyph colors so they read at a glance.
    static func color(for tile: Tile, theme: Theme = ThemeCatalog.ivory) -> UIColor {
        let base = baseColor(for: tile)
        return adjust(base, for: theme)
    }

    private static func baseColor(for tile: Tile) -> UIColor {
        switch tile.suit {
        case .bamboo: return UIColor(red: 0.18, green: 0.55, blue: 0.30, alpha: 1.0)
        case .dots:   return UIColor(red: 0.78, green: 0.22, blue: 0.24, alpha: 1.0)
        case .characters: return UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1.0)
        case .winds:  return UIColor(red: 0.20, green: 0.25, blue: 0.38, alpha: 1.0)
        case .dragons:
            switch tile.rank {
            case 1: return UIColor(red: 0.85, green: 0.18, blue: 0.20, alpha: 1.0)
            case 2: return UIColor(red: 0.22, green: 0.60, blue: 0.30, alpha: 1.0)
            default: return UIColor(white: 0.28, alpha: 1.0)
            }
        case .flowers: return UIColor(red: 0.80, green: 0.40, blue: 0.55, alpha: 1.0)
        case .seasons: return UIColor(red: 0.88, green: 0.55, blue: 0.20, alpha: 1.0)
        }
    }

    /// Pulls colors toward white on dark-faced themes, slightly tones
    /// them down on cream-faced themes so they don't fight the warm tone.
    private static func adjust(_ base: UIColor, for theme: Theme) -> UIColor {
        let faceBrightness = brightness(of: theme.tileFace)
        if faceBrightness < 0.40 {
            // Dark face — push toward white for contrast.
            return base.lifted(toward: .white, by: 0.55)
        } else if faceBrightness < 0.70 {
            // Mid face (rare) — small lift.
            return base.lifted(toward: .white, by: 0.20)
        } else {
            // Light face — base palette already works.
            return base
        }
    }

    private static func brightness(of color: UIColor) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        // Relative luminance approximation.
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    private static func render(tile: Tile, height: CGFloat, theme: Theme) -> UIImage {
        let w = height * 0.78        // glyph area aspect, narrower than tile
        let size = CGSize(width: w, height: height)
        let renderer = UIGraphicsImageRenderer(size: size,
                                               format: UIGraphicsImageRendererFormat.preferred())
        return renderer.image { ctx in
            let cg = ctx.cgContext
            let rect = CGRect(origin: .zero, size: size)
            let color = color(for: tile, theme: theme)
            switch tile.suit {
            case .dots:        drawDots(rank: tile.rank, in: rect, ctx: cg, color: color)
            case .bamboo:      drawBamboo(rank: tile.rank, in: rect, ctx: cg, color: color)
            case .characters:  drawCharacters(rank: tile.rank, in: rect, color: color)
            case .winds:       drawWind(rank: tile.rank, in: rect, color: color)
            case .dragons:     drawDragon(rank: tile.rank, in: rect, color: color)
            case .flowers:     drawFlower(rank: tile.rank, in: rect, color: color)
            case .seasons:     drawSeason(rank: tile.rank, in: rect, color: color)
            }
        }
    }

    // MARK: - Dots

    private static func drawDots(rank: Int, in rect: CGRect, ctx: CGContext, color: UIColor) {
        // Classic Mahjong dot patterns. Coordinates are normalized 0..1
        // inside the glyph rect (rect.size).
        let coordinates: [[(CGFloat, CGFloat)]] = [
            [(0.50, 0.50)],                                                   // 1
            [(0.30, 0.30), (0.70, 0.70)],                                     // 2
            [(0.28, 0.28), (0.50, 0.50), (0.72, 0.72)],                       // 3
            [(0.28, 0.30), (0.72, 0.30), (0.28, 0.70), (0.72, 0.70)],         // 4
            [(0.28, 0.25), (0.72, 0.25), (0.50, 0.50), (0.28, 0.75), (0.72, 0.75)], // 5
            [(0.30, 0.25), (0.30, 0.50), (0.30, 0.75),                        // 6
             (0.70, 0.25), (0.70, 0.50), (0.70, 0.75)],
            [(0.30, 0.20), (0.50, 0.30), (0.70, 0.20),                        // 7
             (0.30, 0.55), (0.50, 0.55), (0.70, 0.55),
             (0.50, 0.80)],
            [(0.30, 0.20), (0.70, 0.20), (0.30, 0.40), (0.70, 0.40),          // 8
             (0.30, 0.60), (0.70, 0.60), (0.30, 0.80), (0.70, 0.80)],
            [(0.25, 0.20), (0.50, 0.20), (0.75, 0.20),                        // 9
             (0.25, 0.50), (0.50, 0.50), (0.75, 0.50),
             (0.25, 0.80), (0.50, 0.80), (0.75, 0.80)]
        ]
        let pattern = coordinates[max(0, min(8, rank - 1))]
        // Tighter inset so dots stay big and readable.
        let inset = rect.insetBy(dx: rect.width * 0.10, dy: rect.height * 0.08)
        let dotRadius = min(inset.width, inset.height) * (rank <= 4 ? 0.16 : 0.13)
        for (nx, ny) in pattern {
            let px = inset.minX + nx * inset.width
            let py = inset.minY + ny * inset.height
            let dotRect = CGRect(x: px - dotRadius, y: py - dotRadius,
                                 width: dotRadius * 2, height: dotRadius * 2)
            // Three-color dot: white center, color body, dark rim.
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fillEllipse(in: dotRect.insetBy(dx: dotRadius * 0.55,
                                                dy: dotRadius * 0.55))
            ctx.setFillColor(color.cgColor)
            ctx.setBlendMode(.normal)
            ctx.addEllipse(in: dotRect.insetBy(dx: 1, dy: 1))
            ctx.setStrokeColor(color.darker().cgColor)
            ctx.setLineWidth(max(1, dotRadius * 0.15))
            ctx.drawPath(using: .fillStroke)
        }
    }

    // MARK: - Bamboo

    private static func drawBamboo(rank: Int, in rect: CGRect, ctx: CGContext, color: UIColor) {
        // Layout the bamboo sticks in a grid. Rank 1 gets a stylized bird
        // sometimes in traditional sets, but a single big stick reads
        // most legibly.
        let counts: [(rows: Int, cols: Int)] = [
            (1, 1), (1, 2), (1, 3),    // 1-3
            (2, 2), (3, 2), (2, 3),    // 4-6 (5 = top+4 grid)
            (3, 3), (4, 2), (3, 3)     // 7-9 (special arrangements)
        ]
        let plan = counts[max(0, min(8, rank - 1))]

        var placements: [CGPoint] = []
        let inset = rect.insetBy(dx: rect.width * 0.18, dy: rect.height * 0.08)

        switch rank {
        case 5:
            // 5 = 4 corners + center  (drawn 2+1+2 visually)
            placements = [
                CGPoint(x: 0.25, y: 0.25), CGPoint(x: 0.75, y: 0.25),
                CGPoint(x: 0.50, y: 0.50),
                CGPoint(x: 0.25, y: 0.75), CGPoint(x: 0.75, y: 0.75)
            ]
        case 7:
            placements = [
                CGPoint(x: 0.50, y: 0.16),
                CGPoint(x: 0.25, y: 0.45), CGPoint(x: 0.50, y: 0.45), CGPoint(x: 0.75, y: 0.45),
                CGPoint(x: 0.25, y: 0.78), CGPoint(x: 0.50, y: 0.78), CGPoint(x: 0.75, y: 0.78)
            ]
        case 9:
            placements = []
            for r in 0..<3 {
                for c in 0..<3 {
                    placements.append(CGPoint(x: 0.18 + CGFloat(c) * 0.32,
                                              y: 0.15 + CGFloat(r) * 0.35))
                }
            }
        default:
            placements = []
            let rows = plan.rows, cols = plan.cols
            for r in 0..<rows {
                for c in 0..<cols {
                    let nx = cols == 1 ? 0.5 : 0.20 + CGFloat(c) * (0.60 / CGFloat(cols - 1))
                    let ny = rows == 1 ? 0.5 : 0.20 + CGFloat(r) * (0.60 / CGFloat(rows - 1))
                    placements.append(CGPoint(x: nx, y: ny))
                }
            }
        }

        // Stick dimensions sized to fit the densest arrangement.
        let stickW = inset.width * (rank == 1 ? 0.22 : 0.16)
        let stickH = inset.height * (rank == 1 ? 0.55 : 0.20)

        for p in placements {
            let cx = inset.minX + p.x * inset.width
            let cy = inset.minY + p.y * inset.height
            drawSingleBamboo(at: CGPoint(x: cx, y: cy),
                             width: stickW, height: stickH,
                             color: color, ctx: ctx)
        }
    }

    private static func drawSingleBamboo(at center: CGPoint, width: CGFloat,
                                         height: CGFloat,
                                         color: UIColor, ctx: CGContext) {
        let body = CGRect(x: center.x - width / 2, y: center.y - height / 2,
                          width: width, height: height)
        // Outer dark border.
        ctx.setFillColor(color.darker(0.20).cgColor)
        let outerPath = UIBezierPath(roundedRect: body,
                                     cornerRadius: width * 0.40).cgPath
        ctx.addPath(outerPath); ctx.fillPath()
        // Inner light fill.
        let inner = body.insetBy(dx: width * 0.18, dy: height * 0.04)
        ctx.setFillColor(color.cgColor)
        ctx.addPath(UIBezierPath(roundedRect: inner,
                                 cornerRadius: width * 0.30).cgPath)
        ctx.fillPath()
        // Two horizontal node lines.
        let nodeColor = color.darker(0.30)
        ctx.setStrokeColor(nodeColor.cgColor)
        ctx.setLineWidth(max(0.5, width * 0.08))
        for ny in [0.33, 0.66] {
            let y = body.minY + body.height * CGFloat(ny)
            ctx.move(to: CGPoint(x: body.minX + width * 0.18, y: y))
            ctx.addLine(to: CGPoint(x: body.maxX - width * 0.18, y: y))
        }
        ctx.strokePath()
    }

    // MARK: - Character-based suits

    private static func drawCharacters(rank: Int, in rect: CGRect, color: UIColor) {
        // Chinese number stacked above 萬 (wan, "ten thousand").
        let numerals = ["一","二","三","四","五","六","七","八","九"]
        let top = numerals[max(0, min(8, rank - 1))]
        drawTwoLine(top: top, bottom: "萬", in: rect, color: color)
    }

    private static func drawWind(rank: Int, in rect: CGRect, color: UIColor) {
        let chars = ["東", "南", "西", "北"]
        let c = chars[max(0, min(3, rank - 1))]
        drawSingle(c, in: rect, color: color)
    }

    private static func drawDragon(rank: Int, in rect: CGRect, color: UIColor) {
        // 中 (Red), 發 (Green), 白 (White — rendered as a hollow rectangle)
        switch rank {
        case 1: drawSingle("中", in: rect, color: color)
        case 2: drawSingle("發", in: rect, color: color)
        default: drawWhiteDragon(in: rect, color: color)
        }
    }

    private static func drawFlower(rank: Int, in rect: CGRect, color: UIColor) {
        // 梅 (Plum), 蘭 (Orchid), 菊 (Chrysanthemum), 竹 (Bamboo)
        let chars = ["梅", "蘭", "菊", "竹"]
        let small = ["①","②","③","④"]
        let c = chars[max(0, min(3, rank - 1))]
        let idx = small[max(0, min(3, rank - 1))]
        drawTwoLine(top: idx, bottom: c, in: rect, color: color, topScale: 0.40)
    }

    private static func drawSeason(rank: Int, in rect: CGRect, color: UIColor) {
        // 春 夏 秋 冬
        let chars = ["春", "夏", "秋", "冬"]
        let small = ["①","②","③","④"]
        let c = chars[max(0, min(3, rank - 1))]
        let idx = small[max(0, min(3, rank - 1))]
        drawTwoLine(top: idx, bottom: c, in: rect, color: color, topScale: 0.40)
    }

    // MARK: - Text helpers

    /// Hollow rectangle used for White Dragon (haku / soap).
    private static func drawWhiteDragon(in rect: CGRect, color: UIColor) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let inset = rect.insetBy(dx: rect.width * 0.18, dy: rect.height * 0.20)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(max(2, rect.width * 0.06))
        ctx.stroke(inset)
        // Two short diagonal accents in the corners.
        ctx.setLineWidth(max(1, rect.width * 0.03))
        let span: CGFloat = rect.width * 0.08
        for (start, dx, dy) in [
            (CGPoint(x: inset.minX + span, y: inset.minY), -span, -span),
            (CGPoint(x: inset.maxX - span, y: inset.minY),  span, -span),
            (CGPoint(x: inset.minX + span, y: inset.maxY), -span,  span),
            (CGPoint(x: inset.maxX - span, y: inset.maxY),  span,  span)
        ] {
            ctx.move(to: start)
            ctx.addLine(to: CGPoint(x: start.x + dx, y: start.y + dy))
        }
        ctx.strokePath()
    }

    /// Draws a single Chinese character filling the rect.
    private static func drawSingle(_ text: String, in rect: CGRect, color: UIColor) {
        let fontSize = min(rect.width, rect.height) * 0.82
        let font = UIFont(name: "PingFangTC-Semibold", size: fontSize)
            ?? UIFont.systemFont(ofSize: fontSize, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let size = s.size()
        s.draw(at: CGPoint(x: rect.midX - size.width / 2,
                           y: rect.midY - size.height / 2))
    }

    /// Two stacked characters: small number on top, suit ideogram below.
    private static func drawTwoLine(top: String, bottom: String,
                                    in rect: CGRect, color: UIColor,
                                    topScale: CGFloat = 0.36) {
        let topFontSize = rect.height * topScale
        let bottomFontSize = rect.height * 0.52
        let topFont = UIFont(name: "PingFangTC-Semibold", size: topFontSize)
            ?? UIFont.systemFont(ofSize: topFontSize, weight: .bold)
        let bottomFont = UIFont(name: "PingFangTC-Semibold", size: bottomFontSize)
            ?? UIFont.systemFont(ofSize: bottomFontSize, weight: .heavy)
        let topAttrs: [NSAttributedString.Key: Any] = [
            .font: topFont, .foregroundColor: color
        ]
        let bottomAttrs: [NSAttributedString.Key: Any] = [
            .font: bottomFont, .foregroundColor: color
        ]
        let topStr = NSAttributedString(string: top, attributes: topAttrs)
        let bottomStr = NSAttributedString(string: bottom, attributes: bottomAttrs)
        let topSize = topStr.size()
        let bottomSize = bottomStr.size()
        let totalH = topSize.height * 0.85 + bottomSize.height
        let startY = rect.midY - totalH / 2
        topStr.draw(at: CGPoint(x: rect.midX - topSize.width / 2, y: startY))
        bottomStr.draw(at: CGPoint(x: rect.midX - bottomSize.width / 2,
                                   y: startY + topSize.height * 0.78))
    }
}

private extension UIColor {
    /// Darkens by ``amount`` (0…1) in HSB space.
    func darker(_ amount: CGFloat = 0.15) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: min(1, s + amount * 0.4),
                       brightness: max(0, b - amount),
                       alpha: a)
    }

    /// Blends this color toward ``other`` by ``amount`` (0..1) in RGB.
    /// Used to lift glyph colors toward white on dark-faced themes.
    func lifted(toward other: UIColor, by amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = max(0, min(1, amount))
        return UIColor(
            red:   r1 + (r2 - r1) * t,
            green: g1 + (g2 - g1) * t,
            blue:  b1 + (b2 - b1) * t,
            alpha: a1
        )
    }
}
