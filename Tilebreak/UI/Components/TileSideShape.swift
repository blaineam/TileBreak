import SwiftUI

/// Side-wall polygon used behind every SwiftUI tile preview in the
/// app (welcome hero, tutorial illustrations, settings face-set
/// previews, decorative TitleTile, …). Same shape used by the
/// in-game ``TileNode`` (SpriteKit) and the app icon (CoreGraphics)
/// so tiles read identically wherever they appear.
///
/// The slants at TR and BL connect the face's rounded corners to the
/// back's rounded corners at the 45° MIDPOINT of each arc, not at
/// the edge tangent points. The midpoint's tangent is itself
/// diagonal, so a straight line from face midpoint to back midpoint
/// flows smoothly out of the rounded surface instead of kinking off
/// the edge.
///
/// Coordinate system: SwiftUI (+Y down). The face occupies the
/// top-left `(width - depth*0.55) × (height - depth)` region of the
/// shape's rect; the back is shifted by `(depth*0.55, depth)`. Back
/// keeps a partial TR arc (midpoint → right tangent), a full BR
/// arc, and a partial BL arc (bottom tangent → midpoint).
struct TileSideShape: Shape {
    let depth: CGFloat
    let corner: CGFloat

    /// Horizontal offset of the back relative to the face, as a
    /// fraction of `depth`. Matches the in-game and icon renderers.
    static let dxRatio: CGFloat = 0.55

    func path(in rect: CGRect) -> Path {
        let dx = depth * Self.dxRatio
        let dy = depth
        let k = corner * (1 - sqrt(2.0) / 2)  // midpoint inset from rect corner
        let faceMaxX = rect.maxX - dx
        let faceMaxY = rect.maxY - dy
        let backTRcenter = CGPoint(x: rect.maxX - corner, y: rect.minY + dy + corner)
        let backBRcenter = CGPoint(x: rect.maxX - corner, y: rect.maxY - corner)
        let backBLcenter = CGPoint(x: rect.minX + dx + corner, y: rect.maxY - corner)
        var p = Path()
        p.move(to: CGPoint(x: faceMaxX - k, y: rect.minY + k))
        p.addLine(to: CGPoint(x: rect.maxX - k, y: rect.minY + dy + k))
        p.addArc(center: backTRcenter, radius: corner,
                 startAngle: .degrees(-45), endAngle: .degrees(0),
                 clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        p.addArc(center: backBRcenter, radius: corner,
                 startAngle: .degrees(0), endAngle: .degrees(90),
                 clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + dx + corner, y: rect.maxY))
        p.addArc(center: backBLcenter, radius: corner,
                 startAngle: .degrees(90), endAngle: .degrees(135),
                 clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + k, y: faceMaxY - k))
        p.closeSubpath()
        return p
    }
}
