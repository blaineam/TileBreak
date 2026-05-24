import SwiftUI

/// SwiftUI rendering of a Mahjong tile face for static / decorative use
/// (title screen, tutorial, end screen). Shares the faux-depth look of
/// the in-game ``TileNode`` but doesn't need a SpriteKit scene.
struct TitleTile: View {
    let glyph: String
    let glyphColor: Color
    var faceColor: Color = Color(red: 0.98, green: 0.96, blue: 0.91)
    var bevelColor: Color = Color(red: 0.78, green: 0.74, blue: 0.65)
    var width: CGFloat = 70
    var height: CGFloat = 90

    var body: some View {
        let corner = width * 0.16
        let bevel = height * 0.10

        ZStack(alignment: .top) {
            // Drop shadow (cast below + right)
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.black.opacity(0.45))
                .frame(width: width, height: height)
                .offset(x: bevel * 0.5, y: bevel * 1.6)
                .blur(radius: 6)

            // Chamfered side wall — same shape as the in-game tile so
            // decorative tiles read identically everywhere.
            TileSideShape(depth: bevel, corner: corner)
                .fill(bevelColor)
                .frame(width: width + bevel * TileSideShape.dxRatio,
                       height: height + bevel)
                .offset(x: bevel * TileSideShape.dxRatio / 2)

            // Face.
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(faceColor)
                    .frame(width: width, height: height)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.25), lineWidth: 1)
                    )

                // Top highlight band — gives the face a "lit from above" feel.
                RoundedRectangle(cornerRadius: corner * 0.7, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.7),
                                 Color.white.opacity(0.0)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .frame(width: width * 0.78, height: height * 0.30)
                    .padding(.top, height * 0.07)

                Text(glyph)
                    .font(.system(size: height * 0.62))
                    .foregroundStyle(glyphColor)
                    .frame(width: width, height: height)
            }
        }
        .frame(width: width + bevel, height: height + bevel * 1.6, alignment: .topLeading)
    }
}

#Preview {
    HStack(spacing: 12) {
        TitleTile(glyph: "🀐", glyphColor: .green)
        TitleTile(glyph: "🀙", glyphColor: .red)
        TitleTile(glyph: "🀄", glyphColor: .red)
    }
    .padding()
    .background(Color.black)
}
