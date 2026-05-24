// Generates Apps/Tilebreak/Tilebreak/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
//
// Distinctive Tilebreak icon: two matching Red Dragon tiles flanking a
// vivid sunburst at the moment of a match. Captures the core
// gameplay (matching pair → break) and pulls away from the standard
// "stack of tiles on jade green" template every other Mahjong app
// ships with. Deep indigo background + hot orange burst is the visual
// hook on the home screen.
//
// Run: swift Tools/generate_icon.swift
import AppKit
import CoreText
import Foundation

let size = CGSize(width: 1024, height: 1024)
let rect = CGRect(origin: .zero, size: size)

let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil,
                    width: Int(size.width), height: Int(size.height),
                    bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// MARK: - Background

// Deep indigo → violet → near-black. Distinctive vs the sea of
// green Mahjong icons. Cool tones throw the warm burst into relief.
let topColor    = CGColor(red: 0.16, green: 0.08, blue: 0.38, alpha: 1.0)  // indigo
let midColor    = CGColor(red: 0.10, green: 0.05, blue: 0.24, alpha: 1.0)
let bottomColor = CGColor(red: 0.04, green: 0.02, blue: 0.10, alpha: 1.0)  // near-black
let bgGradient = CGGradient(colorsSpace: cs,
                            colors: [topColor, midColor, bottomColor] as CFArray,
                            locations: [0, 0.5, 1])!
ctx.drawLinearGradient(bgGradient,
                       start: CGPoint(x: 0, y: size.height),
                       end: CGPoint(x: 0, y: 0),
                       options: [])

// Center warm-up: a soft orange radial glow under the burst so the
// dark indigo absorbs into warm light at the center of the image.
let warmGlow = CGGradient(
    colorsSpace: cs,
    colors: [
        CGColor(red: 1.00, green: 0.55, blue: 0.18, alpha: 0.55),
        CGColor(red: 0.95, green: 0.30, blue: 0.40, alpha: 0.20),
        CGColor(red: 0.10, green: 0.05, blue: 0.24, alpha: 0.0)
    ] as CFArray,
    locations: [0, 0.45, 1])!
ctx.drawRadialGradient(warmGlow,
                       startCenter: CGPoint(x: size.width / 2, y: size.height / 2),
                       startRadius: 0,
                       endCenter: CGPoint(x: size.width / 2, y: size.height / 2),
                       endRadius: size.width * 0.55,
                       options: [])

// Outer vignette.
let vignette = CGGradient(colorsSpace: cs,
                          colors: [CGColor(gray: 0, alpha: 0),
                                   CGColor(gray: 0, alpha: 0.40)] as CFArray,
                          locations: [0.55, 1.0])!
ctx.drawRadialGradient(vignette,
                       startCenter: CGPoint(x: size.width / 2, y: size.height / 2),
                       startRadius: 0,
                       endCenter: CGPoint(x: size.width / 2, y: size.height / 2),
                       endRadius: size.width * 0.72,
                       options: [])

// MARK: - Tile geometry helpers

enum Face {
    case dots(Int)
    case bamboo(Int)
    case characters(String)
}

struct Tile {
    let center: CGPoint
    let tileSize: CGSize
    let rotation: CGFloat
    let face: Face
    let glyphColor: NSColor
}

/// Side-wall polygon connecting face → back rounded corners at the
/// 45° midpoint of each arc, so the slant flows out of the face
/// curve smoothly. Back keeps a partial TR arc (midpoint → right
/// tangent), a full BR arc, and a partial BL arc.
func drawSideWalls(in ctx: CGContext, rect r: CGRect,
                   corner: CGFloat, depth: CGFloat,
                   wallColor: CGColor, bottomColor: CGColor) {
    let dx = depth * 0.55
    let dy = depth
    let k = corner * (1 - sqrt(2.0) / 2)
    let backTRcenter = CGPoint(x: r.maxX + dx - corner, y: r.maxY - dy - corner)
    let backBRcenter = CGPoint(x: r.maxX + dx - corner, y: r.minY - dy + corner)
    let backBLcenter = CGPoint(x: r.minX + dx + corner, y: r.minY - dy + corner)
    let path = CGMutablePath()
    path.move(to: CGPoint(x: r.maxX - k, y: r.maxY - k))
    path.addLine(to: CGPoint(x: r.maxX + dx - k, y: r.maxY - dy - k))
    path.addArc(center: backTRcenter, radius: corner,
                startAngle: .pi / 4, endAngle: 0, clockwise: true)
    path.addLine(to: CGPoint(x: r.maxX + dx, y: r.minY - dy + corner))
    path.addArc(center: backBRcenter, radius: corner,
                startAngle: 0, endAngle: -.pi / 2, clockwise: true)
    path.addLine(to: CGPoint(x: r.minX + dx + corner, y: r.minY - dy))
    path.addArc(center: backBLcenter, radius: corner,
                startAngle: -.pi / 2, endAngle: -3 * .pi / 4, clockwise: true)
    path.addLine(to: CGPoint(x: r.minX + k, y: r.minY + k))
    path.closeSubpath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: cs,
        colors: [wallColor, bottomColor] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: 0, y: r.maxY),
                           end: CGPoint(x: 0, y: r.minY - dy),
                           options: [])
    ctx.restoreGState()
}

func drawCharacter(_ text: String, in r: CGRect, color: NSColor, ctx: CGContext) {
    let fontSize = min(r.width, r.height) * 0.78
    let font = NSFont(name: "PingFangTC-Semibold", size: fontSize)
        ?? NSFont.systemFont(ofSize: fontSize, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let s = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(s)
    // Typographic bounds — width is the advance, ascent/descent give
    // the cap-line geometry. Independent of context rotation, so two
    // tiles rotated in opposite directions both get the SAME glyph
    // placement relative to the tile. CTLineGetImageBounds (the
    // previous approach) reads the inked pixel rect through the
    // current CTM and produced asymmetric offsets when the two
    // tiles tilted opposite ways.
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    var leading: CGFloat = 0
    let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
    let height = ascent + descent
    let baseline = CGPoint(
        x: r.midX - width / 2,
        y: r.midY - height / 2 + descent
    )
    ctx.textPosition = baseline
    CTLineDraw(line, ctx)
}

func drawTile(_ t: Tile, in ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: t.center.x, y: t.center.y)
    ctx.rotate(by: t.rotation)
    let r = CGRect(x: -t.tileSize.width / 2, y: -t.tileSize.height / 2,
                   width: t.tileSize.width, height: t.tileSize.height)
    let corner = t.tileSize.width * 0.18
    let depth = t.tileSize.height * 0.14

    // Drop shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 10, height: -22),
                  blur: 36,
                  color: CGColor(gray: 0, alpha: 0.60))
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner,
                       transform: nil))
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    drawSideWalls(in: ctx, rect: r, corner: corner, depth: depth,
                  wallColor: CGColor(red: 0.78, green: 0.74, blue: 0.65, alpha: 1),
                  bottomColor: CGColor(red: 0.55, green: 0.50, blue: 0.42, alpha: 1))

    // Face.
    let facePath = CGPath(roundedRect: r, cornerWidth: corner, cornerHeight: corner,
                          transform: nil)
    ctx.addPath(facePath)
    ctx.setFillColor(CGColor(red: 0.99, green: 0.97, blue: 0.93, alpha: 1))
    ctx.fillPath()

    // Top highlight.
    ctx.saveGState()
    ctx.addPath(facePath)
    ctx.clip()
    let hl = CGGradient(colorsSpace: cs,
                        colors: [CGColor(gray: 1, alpha: 0.60),
                                 CGColor(gray: 1, alpha: 0)] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(hl,
                           start: CGPoint(x: 0, y: r.maxY),
                           end: CGPoint(x: 0, y: r.maxY - t.tileSize.height * 0.35),
                           options: [])
    ctx.restoreGState()

    // Stroke.
    ctx.addPath(facePath)
    ctx.setStrokeColor(CGColor(gray: 0.30, alpha: 0.85))
    ctx.setLineWidth(3)
    ctx.strokePath()

    // Face glyph.
    let glyphRect = r.insetBy(dx: t.tileSize.width * 0.10,
                              dy: t.tileSize.height * 0.08)
    switch t.face {
    case .characters(let s):
        drawCharacter(s, in: glyphRect, color: t.glyphColor, ctx: ctx)
    case .dots, .bamboo:
        break  // not used on the new icon — characters carry the look
    }

    ctx.restoreGState()
}

// MARK: - Match burst

/// A 12-ray sunburst centered at `c`, alternating long + short rays
/// like a stylized explosion / spark. Filled with a hot
/// orange→yellow→white gradient for the "matched!" energy moment.
func drawBurst(at c: CGPoint, outerRadius: CGFloat, innerRadius: CGFloat,
               longCount: Int, shortRatio: CGFloat,
               ctx: CGContext) {
    let total = longCount * 2  // alternating long/short
    let path = CGMutablePath()
    for i in 0..<total {
        let angle = (CGFloat(i) / CGFloat(total)) * 2 * .pi - .pi / 2
        let isLong = (i % 2 == 0)
        let pointR = isLong ? outerRadius : outerRadius * shortRatio
        let pointX = c.x + cos(angle) * pointR
        let pointY = c.y + sin(angle) * pointR
        // Connect outer points through inner waist points.
        let waistAngle = angle + .pi / CGFloat(total)
        let waistX = c.x + cos(waistAngle) * innerRadius
        let waistY = c.y + sin(waistAngle) * innerRadius
        if i == 0 {
            path.move(to: CGPoint(x: pointX, y: pointY))
        } else {
            path.addLine(to: CGPoint(x: pointX, y: pointY))
        }
        path.addLine(to: CGPoint(x: waistX, y: waistY))
    }
    path.closeSubpath()

    // Outer glow halo.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 60,
                  color: CGColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 0.95))
    ctx.addPath(path)
    ctx.setFillColor(CGColor(red: 1.0, green: 0.85, blue: 0.35, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient fill (radial: yellow-white core → hot orange tips).
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let burstGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.00, green: 1.00, blue: 0.95, alpha: 1.0),
            CGColor(red: 1.00, green: 0.92, blue: 0.40, alpha: 1.0),
            CGColor(red: 1.00, green: 0.55, blue: 0.18, alpha: 1.0),
            CGColor(red: 0.90, green: 0.30, blue: 0.20, alpha: 1.0)
        ] as CFArray,
        locations: [0, 0.35, 0.75, 1.0])!
    ctx.drawRadialGradient(burstGrad,
                           startCenter: c, startRadius: 0,
                           endCenter: c, endRadius: outerRadius,
                           options: [])
    ctx.restoreGState()

    // Bright white core.
    ctx.saveGState()
    let coreR = innerRadius * 0.95
    let coreGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 0.65),
            CGColor(red: 1, green: 0.95, blue: 0.75, alpha: 0)
        ] as CFArray,
        locations: [0, 0.5, 1])!
    ctx.drawRadialGradient(coreGrad,
                           startCenter: c, startRadius: 0,
                           endCenter: c, endRadius: coreR * 1.6,
                           options: [])
    ctx.restoreGState()
}

/// Scatter of small spark particles around `c`. Adds motion and
/// keeps the burst from feeling stamped-on-flat.
func drawSparks(around c: CGPoint, ctx: CGContext) {
    struct Spark { let dx: CGFloat; let dy: CGFloat; let r: CGFloat; let alpha: CGFloat }
    let sparks: [Spark] = [
        Spark(dx: -300, dy:  280, r: 10, alpha: 0.95),
        Spark(dx:  290, dy:  260, r: 12, alpha: 0.90),
        Spark(dx: -340, dy: -240, r:  8, alpha: 0.85),
        Spark(dx:  330, dy: -200, r: 11, alpha: 0.95),
        Spark(dx: -180, dy:  340, r:  6, alpha: 0.85),
        Spark(dx:  200, dy:  330, r:  7, alpha: 0.85),
        Spark(dx: -380, dy:   30, r:  9, alpha: 0.90),
        Spark(dx:  390, dy:   10, r:  9, alpha: 0.90),
        Spark(dx: -120, dy: -360, r:  5, alpha: 0.75),
        Spark(dx:  140, dy: -350, r:  6, alpha: 0.80),
        Spark(dx:    0, dy: -380, r:  7, alpha: 0.85),
        Spark(dx:    0, dy:  390, r:  8, alpha: 0.85)
    ]
    for s in sparks {
        let center = CGPoint(x: c.x + s.dx, y: c.y + s.dy)
        let rect = CGRect(x: center.x - s.r, y: center.y - s.r,
                          width: s.r * 2, height: s.r * 2)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: s.r * 2.2,
                      color: CGColor(red: 1, green: 0.85, blue: 0.40, alpha: s.alpha))
        ctx.setFillColor(CGColor(red: 1, green: 0.95, blue: 0.80, alpha: s.alpha))
        ctx.fillEllipse(in: rect)
        ctx.restoreGState()
    }
}

// MARK: - Composition

let burstCenter = CGPoint(x: size.width / 2, y: size.height / 2)

// Two matching Red Dragon tiles flanking the burst. The LEFT tile
// rotates clockwise (negative angle in y-up CG) so its top tilts
// toward center; the RIGHT tile rotates counter-clockwise so its
// top also tilts toward center — together they form an inward
// "kissing" lean. Tile centers are pushed further apart than
// before so the smaller central burst sits BETWEEN the faces
// rather than covering both characters.
let tileW: CGFloat = 380
let tileH: CGFloat = 490
let redDragon = NSColor(red: 0.85, green: 0.16, blue: 0.18, alpha: 1)
let tiles: [Tile] = [
    Tile(center: CGPoint(x: 250, y: 540),
         tileSize: CGSize(width: tileW, height: tileH),
         rotation: -0.14,
         face: .characters("中"),
         glyphColor: redDragon),
    Tile(center: CGPoint(x: 774, y: 540),
         tileSize: CGSize(width: tileW, height: tileH),
         rotation: 0.14,
         face: .characters("中"),
         glyphColor: redDragon)
]
for t in tiles { drawTile(t, in: ctx) }

// Burst sits BETWEEN the two tiles — smaller outer radius so it
// stops short of each tile's face center and the 中 characters
// stay fully visible.
drawBurst(at: burstCenter, outerRadius: 215, innerRadius: 72,
          longCount: 6, shortRatio: 0.50, ctx: ctx)

// Spark particles scattered around the burst.
drawSparks(around: burstCenter, ctx: ctx)

// MARK: - Write

guard let img = ctx.makeImage() else { fatalError("Failed to render image") }
let rep = NSBitmapImageRep(cgImage: img)
let pngData = rep.representation(using: .png, properties: [:])!

let outputDir = "Tilebreak/Resources/Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath: outputDir,
                                        withIntermediateDirectories: true)
let url = URL(fileURLWithPath: "\(outputDir)/icon-1024.png")
try pngData.write(to: url)
print("Wrote \(url.path) (\(pngData.count) bytes)")
