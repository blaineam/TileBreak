import SpriteKit
import UIKit

/// Renders the active board. Owns no game logic — the SwiftUI host
/// passes ``onTap`` and ``onSelectionChanged`` callbacks driven by
/// ``GameState``.
final class BoardScene: SKScene {
    /// Called when the user taps a tile. Host runs game logic and returns
    /// the outcome so the scene can play the matching animation.
    var onTap: ((Int) -> TapOutcome)?
    /// Called when a successful match has been applied, so the host can
    /// look up the awarded amount for the score popup.
    var onMatchScored: ((Int, Int) -> Int)?

    private var tileNodes: [Int: TileNode] = [:]
    private var nodesByPosition: [Position: TileNode] = [:]
    private var layout: Layout?
    private var tileSize: CGSize = .zero
    private var origin: CGPoint = .zero
    private var stackLift: CGFloat = 0
    private var selectedId: Int?
    private var hintedIds: Set<Int> = []
    var theme: Theme = ThemeCatalog.ivory
    var faceSet: TileFaceSet = TileFaceCatalog.classic

    override func didMove(to view: SKView) {
        backgroundColor = .clear
        view.isMultipleTouchEnabled = false
        view.allowsTransparency = true
        scaleMode = .resizeFill
        view.preferredFramesPerSecond = 60
    }

    /// Initial population of the board.
    func populate(with board: Board, theme: Theme, faceSet: TileFaceSet) {
        self.theme = theme
        self.faceSet = faceSet
        self.layout = board.layout
        removeAllChildren()
        tileNodes.removeAll(keepingCapacity: true)
        nodesByPosition.removeAll(keepingCapacity: true)
        selectedId = nil
        hintedIds.removeAll()
        computeMetrics(for: board.layout)
        for placed in board.placedTiles {
            addTile(placed)
        }
        applyStackZOrder()
    }

    /// Re-renders existing tile positions (e.g. after a shuffle).
    /// Cheaper than full repopulate because we keep node identities.
    func refreshAfterShuffle(_ board: Board) {
        // Remove all current nodes; positions/identities change wholesale.
        for node in tileNodes.values { node.removeFromParent() }
        tileNodes.removeAll(keepingCapacity: true)
        nodesByPosition.removeAll(keepingCapacity: true)
        selectedId = nil
        hintedIds.removeAll()
        for placed in board.placedTiles { addTile(placed) }
        applyStackZOrder()
        flashShuffle()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard let layout else { return }
        computeMetrics(for: layout)
        for (pos, node) in nodesByPosition {
            node.position = point(for: pos)
        }
    }

    private func computeMetrics(for layout: Layout) {
        let bounds = layout.bounds
        let cols = CGFloat(bounds.xRange.upperBound - bounds.xRange.lowerBound) / 2.0
        let rows = CGFloat(bounds.yRange.upperBound - bounds.yRange.lowerBound) / 2.0
        let zMax = CGFloat(bounds.zMax)

        // Reserves matched to the actual SwiftUI overlay heights in
        // GameView: HUD bar + status bar at top, controls bar + home
        // indicator at bottom. iPhone uses proportional reserves with a
        // floor for shorter devices (mini, SE). iPad uses fixed values
        // — the HUD doesn't grow with screen size, so scaling reserves
        // by height was over-reserving ~190px on top + ~206px on bottom
        // and leaving the board way too short for tile_w * cols to
        // equal screen width.
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let topReserve: CGFloat = isPad ? 100 : max(118, size.height * 0.135)
        let bottomReserve: CGFloat = isPad ? 120 : max(128, size.height * 0.150)
        let sideMargin: CGFloat = size.width * 0.010

        let availableW = size.width - sideMargin * 2
        let availableH = size.height - topReserve - bottomReserve

        // Classic narrow Mahjong aspect everywhere — same shape on
        // iPhone and iPad so the tile reads the same. On iPad portrait
        // the 7-col layouts can't simultaneously fill width AND fit
        // height at this aspect (the screen is too tall), so the board
        // is centered with side margins. Better than skewing the tile
        // shape just to fill pixels.
        let aspect: CGFloat = 0.78

        // Each stack layer lifts a tile this fraction of its own
        // height. Identical on both devices — keeping the same ratio
        // makes the brick-stacked layers read as a true 3D stack
        // (clear depth, lower layers obviously underneath upper
        // ones). A reduced iPad ratio flattened the stack and the
        // layer-0 tiles visible between layer-1 brick offsets
        // started reading as missing-tile gaps instead of "the
        // base layer poking through from below".
        let liftRatio: CGFloat = 0.32

        let effectiveRows = rows + zMax * liftRatio

        let tileHByWidth  = (availableW / cols) / aspect
        let tileHByHeight = availableH / effectiveRows
        // iPhone: fit both dimensions strictly. iPad: scale up to fill
        // the wider screen — bias toward width-limited so tiles read
        // big and the board hugs both edges, even if the layout
        // overflows the available height a touch on tall stacks.
        // (Capped at 1.2× the strict height-fit to keep the tallest
        // layouts from going off-screen catastrophically.)
        let tileH: CGFloat = {
            if isPad {
                return min(tileHByWidth, tileHByHeight * 1.2)
            }
            return min(tileHByWidth, tileHByHeight)
        }()
        let tileW = tileH * aspect
        tileSize = CGSize(width: tileW, height: tileH)
        stackLift = tileH * liftRatio

        let totalW = cols * tileW
        let totalH = rows * tileH + zMax * stackLift

        let originX = (size.width - totalW) / 2
            - CGFloat(bounds.xRange.lowerBound) / 2.0 * tileW
        let centerY = bottomReserve + (size.height - topReserve - bottomReserve) / 2
        let originY = centerY - totalH / 2
            - CGFloat(bounds.yRange.lowerBound) / 2.0 * tileH
        origin = CGPoint(x: originX, y: originY)
    }

    private func point(for position: Position) -> CGPoint {
        let tw = tileSize.width
        let th = tileSize.height
        let x = origin.x + (CGFloat(position.x) / 2.0) * tw + tw / 2
        let yIndex = CGFloat(position.y) / 2.0
        let totalRows = CGFloat(layout?.bounds.yRange.upperBound ?? 0) / 2.0
        let yFromTop = totalRows - yIndex - 1
        let y = origin.y + yFromTop * th + th / 2 + CGFloat(position.z) * stackLift
        return CGPoint(x: x, y: y)
    }

    private func addTile(_ placed: PlacedTile) {
        let node = TileNode(tile: placed.tile, size: tileSize,
                            theme: theme, faceSet: faceSet,
                            layer: placed.position.z)
        node.position = point(for: placed.position)
        node.zPosition = stackZ(for: placed.position)
        addChild(node)
        tileNodes[placed.tile.id] = node
        nodesByPosition[placed.position] = node
    }

    private func stackZ(for position: Position) -> CGFloat {
        // Bottom-of-screen tiles cover top-of-screen tiles (and right
        // covers left). This way a tile's downward-extending side
        // wall is hidden behind the face of the tile beneath it
        // instead of rendering in front of it as a dark band — what
        // visually read as "gaps between rows" on iPad. position.y
        // increases going down the board in source coords, so larger
        // y == lower on screen == should render on top of upper rows.
        CGFloat(position.z) * 100
            + CGFloat(position.y) * 0.1
            + CGFloat(position.x) * 0.01
    }

    private func applyStackZOrder() {
        for (pos, node) in nodesByPosition {
            node.zPosition = stackZ(for: pos)
        }
    }

    func setSelection(_ tileId: Int?) {
        if let previous = selectedId, let node = tileNodes[previous] {
            node.setSelected(false)
        }
        if let tileId, let node = tileNodes[tileId] {
            node.setSelected(true)
        }
        selectedId = tileId
    }

    /// Updates the hint highlight. Pass nil to clear.
    func setHinted(_ pair: (Int, Int)?) {
        for id in hintedIds {
            tileNodes[id]?.setHinted(false)
        }
        hintedIds.removeAll()
        if let pair {
            if let a = tileNodes[pair.0] { a.setHinted(true); hintedIds.insert(pair.0) }
            if let b = tileNodes[pair.1] { b.setHinted(true); hintedIds.insert(pair.1) }
        }
    }

    func playInvalidWiggle(firstId: Int?, secondId: Int?) {
        for id in [firstId, secondId].compactMap({ $0 }) {
            tileNodes[id]?.playInvalidWiggle()
        }
    }

    /// Animates removal of a matched pair, spawning particles and score
    /// popup. ``award`` controls the popup magnitude; pass 0 to skip it.
    func removeMatched(firstId: Int, secondId: Int, comboLevel: Int, award: Int) {
        var midpoint = CGPoint.zero
        var count = 0
        for id in [firstId, secondId] {
            guard let node = tileNodes.removeValue(forKey: id) else { continue }
            midpoint.x += node.position.x
            midpoint.y += node.position.y
            count += 1
            if let entry = nodesByPosition.first(where: { $0.value === node }) {
                nodesByPosition.removeValue(forKey: entry.key)
            }
            node.playMatchRemoval { }
        }
        guard count > 0 else { return }
        midpoint.x /= CGFloat(count); midpoint.y /= CGFloat(count)
        addChild(ParticleEffects.matchBurst(at: midpoint, tint: theme.accent,
                                            comboLevel: comboLevel))
        if award > 0 {
            addChild(ParticleEffects.scorePopup(award, at: midpoint, tint: theme.accent,
                                                comboLevel: comboLevel))
        }
    }

    /// Brief white flash overlaying the board, used for shuffle feedback.
    private func flashShuffle() {
        let flash = SKSpriteNode(color: .white, size: size)
        flash.position = CGPoint(x: size.width / 2, y: size.height / 2)
        flash.alpha = 0
        flash.zPosition = 20_000
        flash.blendMode = .add
        addChild(flash)
        flash.run(.sequence([
            .fadeAlpha(to: 0.35, duration: 0.10),
            .fadeOut(withDuration: 0.30),
            .removeFromParent()
        ]))
    }

    /// Spawns the win confetti emitter. Caller is responsible for any
    /// follow-up overlay.
    func playWinConfetti() {
        addChild(ParticleEffects.winConfetti(in: size))
    }

    // MARK: Input

    /// Set by the host so the scene doesn't accept input during pause/end.
    var inputEnabled: Bool = true

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard inputEnabled, let touch = touches.first else { return }
        let p = touch.location(in: self)
        guard let node = topTile(at: p) else { return }
        Haptics.shared.tileTap()
        SoundFX.shared.playTap()
        let outcome = onTap?(node.tileId) ?? .ignored
        switch outcome {
        case .ignored:
            break
        case .selected:
            setSelection(node.tileId)
        case .deselected:
            setSelection(nil)
        case .invalid:
            playInvalidWiggle(firstId: selectedId, secondId: node.tileId)
            setSelection(node.tileId)
            Haptics.shared.invalid()
            SoundFX.shared.playInvalid()
        case let .matched(firstId, secondId):
            setSelection(nil)
            setHinted(nil)
            let award = onMatchScored?(firstId, secondId) ?? 0
            // ComboLevel pulled from the host via onMatchScored side-effect
            // would be cleaner; we infer a mild scale from award size here.
            let comboLevel = min(8, max(1, award / 250))
            removeMatched(firstId: firstId, secondId: secondId,
                          comboLevel: comboLevel, award: award)
            Haptics.shared.match()
            SoundFX.shared.playMatch(combo: comboLevel)
        }
    }

    private func topTile(at p: CGPoint) -> TileNode? {
        var best: TileNode?
        var bestZ: CGFloat = -.greatestFiniteMagnitude
        for node in tileNodes.values {
            let halfW = node.tileSize.width / 2
            let halfH = node.tileSize.height / 2
            let rect = CGRect(x: node.position.x - halfW,
                              y: node.position.y - halfH,
                              width: halfW * 2,
                              height: halfH * 2)
            if rect.contains(p), node.zPosition > bestZ {
                best = node
                bestZ = node.zPosition
            }
        }
        return best
    }
}
