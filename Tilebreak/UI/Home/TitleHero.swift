import SwiftUI

/// Animated cluster of three tiles fanning out, each bobbing on its own
/// phase-offset sine. Renders with the active theme + face set so the
/// welcome screen matches what the player will see in-game.
struct TitleHero: View {
    @State private var didAppear = false
    @Bindable private var settings = GameSettings.shared

    private struct HeroTileSpec {
        let tile: Tile
        let baseRotation: Double
        /// Horizontal offset as a multiple of the base tile width, so
        /// the cluster expands/contracts cleanly with tile size.
        let offsetX: CGFloat
        let bobPhase: Double
        let scale: CGFloat
    }

    /// Three sample tile identities — one each of dots, dragons, bamboo
    /// — so the cluster always shows visual variety. Offsets are in
    /// fractional tile-widths so the cluster scales correctly with the
    /// base tile size.
    private let specs: [HeroTileSpec] = [
        HeroTileSpec(tile: Tile(id: 0, suit: .dots, rank: 5),
                     baseRotation: -16, offsetX: -0.75,
                     bobPhase: 0.0, scale: 0.95),
        HeroTileSpec(tile: Tile(id: 1, suit: .dragons, rank: 1),
                     baseRotation: 0, offsetX: 0,
                     bobPhase: 0.66, scale: 1.10),
        HeroTileSpec(tile: Tile(id: 2, suit: .bamboo, rank: 4),
                     baseRotation: 14, offsetX: 0.75,
                     bobPhase: 1.33, scale: 0.95)
    ]

    /// Ideal base tile size — bumped up on iPad so the hero fills more of
    /// the big screen. Small resizable windows scale this down (see body).
    private var baseTileSize: (CGFloat, CGFloat) {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        return isPad ? (130, 165) : (95, 120)
    }

    /// Cluster footprint in multiples of the base tile size — the layout
    /// box the hero claims. The glow halo intentionally bleeds past it.
    private static let widthFactor: CGFloat = 3.4
    private static let heightFactor: CGFloat = 1.7

    var body: some View {
        let (idealW, idealH) = baseTileSize
        // Claim at most the idiom's ideal footprint, but shrink (keeping
        // aspect) when the window is narrower — iPadOS resizable windows
        // can be far smaller than the device idiom implies. A fixed frame
        // here used to force a >600pt minimum width that pushed the whole
        // home column past small window edges.
        Color.clear
            .aspectRatio((idealW * Self.widthFactor) / (idealH * Self.heightFactor),
                         contentMode: .fit)
            .frame(maxWidth: idealW * Self.widthFactor,
                   maxHeight: idealH * Self.heightFactor)
            .overlay {
                GeometryReader { geo in
                    let scale = min(1, geo.size.width / (idealW * Self.widthFactor))
                    heroCluster(baseW: idealW * scale, baseH: idealH * scale)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .scaleEffect(didAppear ? 1 : 0.6)
            .opacity(didAppear ? 1 : 0)
            .animation(.spring(response: 0.7, dampingFraction: 0.65), value: didAppear)
            .onAppear { didAppear = true }
    }

    private func heroCluster(baseW: CGFloat, baseH: CGFloat) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: AppMotion.isParked)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let theme = settings.theme
            let faceSet = settings.faceSet
            let haloRadius = baseW * 3.0
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [theme.accentColor.opacity(0.22), .clear],
                        center: .center, startRadius: 0, endRadius: haloRadius
                    ))
                    .frame(width: haloRadius * 1.6, height: haloRadius * 1.6)
                    .blur(radius: 18)

                ForEach(Array(specs.enumerated()), id: \.offset) { _, spec in
                    let w = baseW * spec.scale
                    let h = baseH * spec.scale
                    let bob = sin(t * 1.4 + spec.bobPhase * .pi) * (h * 0.06)
                    let sway = sin(t * 0.9 + spec.bobPhase * .pi * 0.7) * 2
                    let xOffset = spec.offsetX * baseW
                    HeroTileView(tile: spec.tile, theme: theme,
                                 faceSet: faceSet, width: w, height: h)
                        .rotationEffect(.degrees(spec.baseRotation + sway))
                        .offset(x: xOffset,
                                y: (spec.scale == 1.10 ? -h * 0.10 : h * 0.06) + CGFloat(bob))
                        .shadow(color: Color(face(spec.tile, in: faceSet).color).opacity(0.30),
                                radius: 18, x: 0, y: 8)
                        .zIndex(Double(-abs(xOffset)))
                }
            }
        }
    }

    private func face(_ tile: Tile, in faceSet: TileFaceSet) -> TileFace {
        faceSet.face(for: tile)
    }
}

/// One tile rendered for the title screen — themed face color, themed
/// bevel, and content from whichever face set the player has chosen.
private struct HeroTileView: View {
    let tile: Tile
    let theme: Theme
    let faceSet: TileFaceSet
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let face = faceSet.face(for: tile)
        let corner = width * 0.16
        let bevel = height * 0.10
        ZStack(alignment: .top) {
            // Shadow.
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.black.opacity(0.45))
                .frame(width: width, height: height)
                .offset(x: bevel * 0.5, y: bevel * 1.6)
                .blur(radius: 6)
            // Chamfered side-wall polygon — diagonals at TR/BL connect
            // face peaks to back peaks so the silhouette reads as one
            // extruded tile, not a rounded face floating above a
            // rounded back. Offset by half the horizontal extension so
            // the shape's face-region centers under the actual face.
            TileSideShape(depth: bevel, corner: corner)
                .fill(Color(theme.tileBevel))
                .frame(width: width + bevel * TileSideShape.dxRatio,
                       height: height + bevel)
                .offset(x: bevel * TileSideShape.dxRatio / 2)
            // Face.
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(theme.tileFace))
                    .frame(width: width, height: height)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(Color(theme.tileStroke), lineWidth: 1)
                    )
                // Top highlight band.
                RoundedRectangle(cornerRadius: corner * 0.7, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color(theme.tileHighlight),
                                 Color(theme.tileHighlight).opacity(0)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .frame(width: width * 0.78, height: height * 0.30)
                    .padding(.top, height * 0.07)
                // Face content from active face set.
                faceContent(face: face)
                    .frame(width: width, height: height)
            }
        }
        .frame(width: width + bevel, height: height + bevel * 1.6,
               alignment: .topLeading)
    }

    @ViewBuilder
    private func faceContent(face: TileFace) -> some View {
        switch face.kind {
        case .text(let s):
            Text(s)
                .font(.system(size: height * 0.62))
                .foregroundStyle(Color(face.color))
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: height * 0.50, weight: .semibold))
                .foregroundStyle(Color(face.color))
        case .classic(let tile):
            Image(uiImage: ClassicTileRenderer.image(
                for: tile, height: height * 0.85, theme: theme
            ))
            .interpolation(.high)
            .resizable()
            .scaledToFit()
            .frame(width: width * 0.85, height: height * 0.85)
        }
    }
}

#Preview {
    ZStack {
        Color.black.ignoresSafeArea()
        TitleHero()
    }
}
