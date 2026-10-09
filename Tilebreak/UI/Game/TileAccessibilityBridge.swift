#if DEBUG
import SwiftUI

/// Debug-only (`-UITestMode`) accessibility bridge for the SpriteKit board.
///
/// Tiles are `SKNode`s, which XCUITest cannot see or address. Under UI-test
/// mode ``GameView`` lays this transparent layer over the board: one
/// accessibility element per tile, at the tile node's on-screen frame, with
///
/// - identifier `tile.<id>`
/// - label `<suit> <rank>` (so a test can tell which tiles match)
/// - value `free` / `blocked`, plus `, selected` and `, hinted`.
///
/// The layer never takes touches (`allowsHitTesting(false)`): a test taps a
/// tile element's coordinate and the touch lands on the `SKView` beneath,
/// so the real `BoardScene.touchesEnded` → `GameState.tap` path runs.
/// Compiled out of Release entirely.
struct TileAccessibilityBridge: View {
    @Bindable var game: GameState
    let scene: BoardScene
    /// Bumped after every node rebuild so frames are re-read.
    let generation: Int

    var body: some View {
        GeometryReader { geo in
            let _ = generation
            let frames = scene.tileFrames()
            let sx = scene.size.width > 1 ? geo.size.width / scene.size.width : 1
            let sy = scene.size.height > 1 ? geo.size.height / scene.size.height : 1
            let placed = game.board.placedTiles.sorted { $0.tile.id < $1.tile.id }
            ForEach(placed) { tile in
                if let frame = frames[tile.tile.id] {
                    Color.white.opacity(0.001)
                        .frame(width: frame.size.width * sx, height: frame.size.height * sy)
                        .accessibilityElement()
                        .accessibilityIdentifier("tile.\(tile.tile.id)")
                        .accessibilityLabel(Text(verbatim: "\(tile.tile.suit.rawValue) \(tile.tile.rank)"))
                        .accessibilityValue(Text(verbatim: state(of: tile)))
                        .accessibilityAddTraits(.isButton)
                        .position(x: frame.center.x * sx,
                                  y: geo.size.height - frame.center.y * sy)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func state(of tile: PlacedTile) -> String {
        var parts = [game.board.isFree(at: tile.position) ? "free" : "blocked"]
        if game.selectedTileId == tile.tile.id { parts.append("selected") }
        if let hint = game.hintedPair, hint.0 == tile.tile.id || hint.1 == tile.tile.id {
            parts.append("hinted")
        }
        return parts.joined(separator: ", ")
    }
}
#endif
