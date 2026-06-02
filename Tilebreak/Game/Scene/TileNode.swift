import SpriteKit
import UIKit

/// A single tile rendered as layered 2D nodes for a faux-depth look.
/// Composition (bottom → top):
///   1. drop shadow (offset, soft)
///   2. side body — chamfered polygon that connects face TR→back TR
///      and back BL→face BL with diagonals so the side reads as one
///      extruded piece, not two stacked rounded rects.
///   3. tile face (rounded rect)
///   4. inner top highlight
///   5. glyph (text label or sprite)
///   6. selection ring + group-match accent
final class TileNode: SKNode {
    let tileId: Int
    private let face: SKShapeNode
    /// Chamfered side-wall polygon drawn behind the face. The top-right
    /// and bottom-left edges are diagonal cuts from the face's corner
    /// peaks straight to the back's corner peaks — that's what removes
    /// the "but" shapes that an offset rounded rect leaves behind.
    private let sideBody: SKShapeNode
    private let shadow: SKShapeNode
    private let highlight: SKShapeNode
    private let glyphNode: SKNode
    private let selectionRing: SKShapeNode
    private var hintGlow: SKNode?
    private var groupRing: SKShapeNode?

    private let tileWidth: CGFloat
    private let tileHeight: CGFloat
    private let bevelDepth: CGFloat
    let theme: Theme

    init(tile: Tile, size: CGSize, theme: Theme, faceSet: TileFaceSet, layer: Int = 0) {
        self.tileId = tile.id
        self.tileWidth = size.width
        self.tileHeight = size.height
        // Side-wall thickness. MUST match the BoardScene's lift
        // ratio (0.12) so the side wall reaches exactly down to the
        // top of the layer-below face. Mismatch = hovering effect.
        self.bevelDepth = size.height * 0.12
        self.theme = theme

        let corner = size.width * 0.18
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2,
                          width: size.width, height: size.height)

        // Side wall — polygon that connects the face's rounded corners
        // to the back's rounded corners at the 45° MIDPOINT of each
        // arc, not at the edge tangent points. The midpoint is where
        // the arc's tangent is itself diagonal, so a straight line
        // from face-midpoint to back-midpoint flows naturally out of
        // the rounded surface instead of kinking off it at the edge.
        // Back's TR/BL keep only the partial arcs (midpoint → edge
        // tangent); back's BR keeps its full rounded corner — the
        // only fully visible exterior corner of the side wall.
        let dx = bevelDepth * 0.55
        let dy = bevelDepth
        let k = corner * (1 - sqrt(2.0) / 2)  // midpoint inset from rect corner
        let backTRcenter = CGPoint(x: rect.maxX + dx - corner, y: rect.maxY - dy - corner)
        let backBRcenter = CGPoint(x: rect.maxX + dx - corner, y: rect.minY - dy + corner)
        let backBLcenter = CGPoint(x: rect.minX + dx + corner, y: rect.minY - dy + corner)
        let sidePath = CGMutablePath()
        sidePath.move(to: CGPoint(x: rect.maxX - k, y: rect.maxY - k))
        sidePath.addLine(to: CGPoint(x: rect.maxX + dx - k, y: rect.maxY - dy - k))
        sidePath.addArc(center: backTRcenter, radius: corner,
                        startAngle: .pi / 4, endAngle: 0, clockwise: true)
        sidePath.addLine(to: CGPoint(x: rect.maxX + dx, y: rect.minY - dy + corner))
        sidePath.addArc(center: backBRcenter, radius: corner,
                        startAngle: 0, endAngle: -.pi / 2, clockwise: true)
        sidePath.addLine(to: CGPoint(x: rect.minX + dx + corner, y: rect.minY - dy))
        sidePath.addArc(center: backBLcenter, radius: corner,
                        startAngle: -.pi / 2, endAngle: -3 * .pi / 4, clockwise: true)
        sidePath.addLine(to: CGPoint(x: rect.minX + k, y: rect.minY + k))
        sidePath.closeSubpath()
        self.sideBody = SKShapeNode(path: sidePath)
        sideBody.fillColor = theme.tileBevel.shifted(brightness: -CGFloat(layer) * 0.03)
        sideBody.strokeColor = .clear
        sideBody.lineWidth = 0
        sideBody.zPosition = -2

        // Tight, low-spread shadow so upper tiles don't cast a long
        // bar of darkness onto the lower tiles (which obscured the
        // playable faces beneath). Scales modestly with layer for a
        // touch of extra depth on the top of the stack, but the
        // offset is locked to bevelDepth so the shadow tracks the
        // actual lift instead of trailing way past it.
        let shadowAlpha: CGFloat = min(0.45, 0.30 + CGFloat(layer) * 0.03)
        let shadowScale: CGFloat = 1.0 + CGFloat(layer) * 0.08
        let shadowRect = rect.offsetBy(
            dx: bevelDepth * 0.45 * shadowScale,
            dy: -bevelDepth * 0.85 * shadowScale
        )
        self.shadow = SKShapeNode(rect: shadowRect, cornerRadius: corner)
        shadow.fillColor = UIColor(white: 0, alpha: shadowAlpha)
        shadow.strokeColor = .clear
        shadow.lineWidth = 0
        shadow.zPosition = -3
        shadow.blendMode = .alpha

        // Slightly brighten the face of upper-layer tiles so they "pop".
        // Subtle dark stroke — low alpha so adjacent tiles' shared
        // borders don't sum into a thick "gap line" the way the old
        // 1.2px/0.7-alpha stroke did, but enough definition that tiles
        // don't blur into a single field of beige.
        self.face = SKShapeNode(rect: rect, cornerRadius: corner)
        face.fillColor = theme.tileFace.shifted(brightness: CGFloat(layer) * 0.035)
        face.strokeColor = theme.tileStroke.withAlphaComponent(0.22)
        face.lineWidth = 1
        face.zPosition = 0

        let hlRect = CGRect(x: rect.minX + corner * 0.4,
                            y: rect.maxY - size.height * 0.18,
                            width: rect.width - corner * 0.8,
                            height: size.height * 0.12)
        self.highlight = SKShapeNode(rect: hlRect, cornerRadius: corner * 0.6)
        highlight.fillColor = theme.tileHighlight
        highlight.strokeColor = .clear
        highlight.lineWidth = 0
        highlight.zPosition = 1

        // Glyph node — text label or SF Symbol sprite depending on face set.
        let tileFace = faceSet.face(for: tile)
        let tinted = TileNode.tint(tileFace.color, forTheme: theme)
        self.glyphNode = TileNode.makeGlyphNode(face: tileFace,
                                                tintedColor: tinted,
                                                tileSize: size,
                                                theme: theme)
        glyphNode.zPosition = 2

        let ringRect = rect.insetBy(dx: -2, dy: -2)
        self.selectionRing = SKShapeNode(rect: ringRect, cornerRadius: corner + 2)
        selectionRing.fillColor = .clear
        selectionRing.strokeColor = theme.accent
        selectionRing.lineWidth = 3
        selectionRing.glowWidth = 4
        selectionRing.alpha = 0
        selectionRing.zPosition = 3

        super.init()

        addChild(shadow)
        addChild(sideBody)
        addChild(face)
        addChild(highlight)
        addChild(glyphNode)
        addChild(selectionRing)

        // Group-match accent: a bold colored ring AND a top banner
        // on tiles whose identity matches by group (flowers / seasons)
        // under American rules. The ring sits above the glyph so it's
        // visible regardless of face set (emoji animals are big and
        // colorful and used to hide a thin amber ring). The top
        // banner is a quick at-a-glance group ID — amber bar on
        // flowers, teal bar on seasons.
        if tile.isGrouped {
            let groupColor = TileNode.groupAccent(for: tile, theme: theme)
            let ringInset: CGFloat = 1.5
            let groupRect = rect.insetBy(dx: ringInset, dy: ringInset)
            let ringLineWidth = max(3.0, size.width * 0.04)
            let ring = SKShapeNode(rect: groupRect, cornerRadius: corner - ringInset)
            ring.fillColor = .clear
            ring.strokeColor = groupColor
            ring.lineWidth = ringLineWidth
            ring.alpha = 1.0
            ring.zPosition = 2.5
            addChild(ring)
            self.groupRing = ring

            // Top banner strip — a thin solid band of the group color
            // across the top of the face. Visible even when the glyph
            // dominates the face.
            let bandHeight = max(4.0, size.height * 0.06)
            let bandRect = CGRect(
                x: rect.minX + corner * 0.55,
                y: rect.maxY - bandHeight - corner * 0.20,
                width: rect.width - corner * 1.10,
                height: bandHeight
            )
            let band = SKShapeNode(rect: bandRect, cornerRadius: bandHeight * 0.45)
            band.fillColor = groupColor
            band.strokeColor = .clear
            band.alpha = 0.95
            band.zPosition = 2.6
            addChild(band)
        }

        isUserInteractionEnabled = false
    }

    /// Soft amber for flowers, soft teal for seasons — the two group-match
    /// suits. Picked so they don't fight the active theme's accent (used
    /// for selection rings).
    private static func groupAccent(for tile: Tile, theme: Theme) -> UIColor {
        switch tile.suit {
        case .flowers: return UIColor(red: 0.95, green: 0.55, blue: 0.30, alpha: 1)
        case .seasons: return UIColor(red: 0.30, green: 0.80, blue: 0.85, alpha: 1)
        default:       return theme.accent
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    var tileSize: CGSize { CGSize(width: tileWidth, height: tileHeight) }

    func setSelected(_ selected: Bool, animated: Bool = true) {
        let target: CGFloat = selected ? 1.0 : 0.0
        if animated {
            selectionRing.run(.fadeAlpha(to: target, duration: 0.12))
        } else {
            selectionRing.alpha = target
        }
    }

    func setHinted(_ hinted: Bool) {
        if hinted {
            guard hintGlow == nil else { return }
            let glow = ParticleEffects.hintGlow(size: tileSize, tint: theme.accent)
            glow.zPosition = -1
            addChild(glow)
            hintGlow = glow
        } else {
            hintGlow?.removeFromParent()
            hintGlow = nil
        }
    }

    func playInvalidWiggle() {
        let amp: CGFloat = 4
        let dur = 0.05
        let seq = SKAction.sequence([
            .moveBy(x:  amp, y: 0, duration: dur),
            .moveBy(x: -amp * 2, y: 0, duration: dur),
            .moveBy(x:  amp * 2, y: 0, duration: dur),
            .moveBy(x: -amp, y: 0, duration: dur)
        ])
        run(seq)
    }

    func playMatchRemoval(completion: @escaping @Sendable () -> Void) {
        let bounce = SKAction.scale(to: 1.15, duration: 0.08)
        bounce.timingMode = .easeOut
        let shrink = SKAction.group([
            .scale(to: 0.2, duration: 0.18),
            .fadeOut(withDuration: 0.18)
        ])
        run(.sequence([bounce, shrink, .removeFromParent()]),
            completion: completion)
    }

    // MARK: - Helpers

    /// Returns either an SKLabelNode (text), an SKSpriteNode for SF
    /// Symbols, or an SKSpriteNode for the procedural Classic face.
    /// The Classic branch needs ``theme`` so the renderer can lift
    /// glyph colors against dark tile faces.
    private static func makeGlyphNode(face: TileFace,
                                      tintedColor: UIColor,
                                      tileSize: CGSize,
                                      theme: Theme) -> SKNode {
        switch face.kind {
        case .text(let s):
            let label = SKLabelNode(text: s)
            label.fontSize = tileSize.height * 0.62
            label.fontColor = tintedColor
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .center
            label.position = CGPoint(x: 0, y: tileSize.height * 0.02)
            return label
        case .symbol(let name):
            let image = TileNode.symbolImage(name: name,
                                             pointSize: tileSize.height * 0.50,
                                             tinted: tintedColor,
                                             theme: theme)
            let texture = SKTexture(image: image)
            let sprite = SKSpriteNode(texture: texture)
            sprite.size = CGSize(
                width: min(tileSize.width * 0.70, image.size.width),
                height: min(tileSize.height * 0.60, image.size.height)
            )
            sprite.colorBlendFactor = 0
            return sprite
        case .classic(let tile):
            let image = ClassicTileRenderer.image(for: tile,
                                                  height: tileSize.height,
                                                  theme: theme)
            let texture = SKTexture(image: image)
            let sprite = SKSpriteNode(texture: texture)
            let scale = (tileSize.height * 0.92) / image.size.height
            sprite.size = CGSize(width: image.size.width * scale,
                                 height: image.size.height * scale)
            sprite.colorBlendFactor = 0
            return sprite
        }
    }

    /// Builds the rendered SF Symbol face image (intrinsic multicolor +
    /// theme-aware contour). Shared by the board and the Settings preview
    /// so the two render identically.
    ///
    /// Prefers SF Symbols' built-in multicolor variants so faces render in
    /// full color (a ladybug is red+black, the sun is yellow, a bolt is
    /// gold) rather than one flat tint. The per-suit `tinted` color is the
    /// palette fallback, so symbols without a multicolor variant still pick
    /// up their suit color (and stay lifted on Midnight).
    static func symbolImage(name: String, pointSize: CGFloat,
                            tinted: UIColor, theme: Theme) -> UIImage {
        let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(UIImage.SymbolConfiguration.preferringMulticolor())
        // Apply the per-suit color with `.automatic` rendering: template
        // (non-multicolor) symbols — most of the Icons set — get tinted to
        // their suit color, while true multicolor symbols keep their
        // intrinsic palette. Baking the tint as a palette color instead
        // would override multicolor for *every* symbol (the two color
        // configs are mutually exclusive, last-applied-wins), which is
        // what made the Icons set collapse to a single color.
        let symbol = (UIImage(systemName: name, withConfiguration: cfg)
            ?? UIImage(systemName: "questionmark.square") ?? UIImage())
            .withTintColor(tinted, renderingMode: .automatic)
        return bakedSymbol(symbol, theme: theme)
    }

    /// The glyph for a face rendered as a bitmap, for the Settings preview
    /// so it matches the board exactly. Returns nil for text (emoji)
    /// faces — render those with a label tinted via ``glyphColor``.
    static func glyphImage(for face: TileFace, theme: Theme,
                           faceHeight: CGFloat) -> UIImage? {
        switch face.kind {
        case .text:
            return nil
        case .symbol(let name):
            return symbolImage(name: name, pointSize: faceHeight * 0.50,
                               tinted: tint(face.color, forTheme: theme),
                               theme: theme)
        case .classic(let t):
            return ClassicTileRenderer.image(for: t, height: faceHeight, theme: theme)
        }
    }

    /// Theme-adjusted color for a face's glyph (applies the Midnight lift),
    /// for callers that render the glyph themselves (e.g. emoji labels).
    static func glyphColor(_ base: UIColor, theme: Theme) -> UIColor {
        tint(base, forTheme: theme)
    }

    /// Rasterizes a (possibly multicolor) SF Symbol into a bitmap with a
    /// solid contour outline around the whole glyph, so light multicolor
    /// fills (clouds, snowflake, moon) stay legible on the tile face. The
    /// contour contrasts the active theme's face — dark on light themes,
    /// light on dark themes — so the same path works everywhere.
    private static func bakedSymbol(_ symbol: UIImage, theme: Theme) -> UIImage {
        let faceLuma = luminance(of: theme.tileFace)
        let contour: UIColor = faceLuma > 0.5
            ? UIColor.black.withAlphaComponent(0.70)
            : UIColor.white.withAlphaComponent(0.85)
        let silhouette = symbol.withTintColor(contour, renderingMode: .alwaysTemplate)

        let radius = max(1.5, symbol.size.height * 0.05)
        let pad = ceil(radius) + 1
        let canvas = CGSize(width: symbol.size.width + pad * 2,
                            height: symbol.size.height + pad * 2)
        let origin = CGPoint(x: pad, y: pad)

        return UIGraphicsImageRenderer(size: canvas).image { _ in
            // Dilate the silhouette by stamping it around a ring, then
            // lay the colored glyph on top.
            let steps = 12
            for i in 0..<steps {
                let a = (CGFloat(i) / CGFloat(steps)) * 2 * .pi
                silhouette.draw(at: CGPoint(x: origin.x + cos(a) * radius,
                                            y: origin.y + sin(a) * radius))
            }
            symbol.draw(at: origin)
        }
    }

    /// Perceptual luminance (0…1) of a color, for picking a contrasting
    /// contour against the tile face.
    private static func luminance(of color: UIColor) -> CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    /// Lifts brightness on the Midnight theme so colored glyphs stay
    /// legible against the dark tile face.
    private static func tint(_ base: UIColor, forTheme theme: Theme) -> UIColor {
        guard theme.id == .midnight else { return base }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        base.getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: min(1, r + 0.30), green: min(1, g + 0.30),
                       blue: min(1, b + 0.30), alpha: a)
    }
}

private extension UIColor {
    /// Adds (positive) or subtracts (negative) lightness in HSB space.
    /// Used by ``TileNode`` to give upper-layer tiles a subtle visual
    /// lift over lower layers.
    func shifted(brightness delta: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: s,
                       brightness: max(0, min(1, b + delta)),
                       alpha: a)
    }
}
