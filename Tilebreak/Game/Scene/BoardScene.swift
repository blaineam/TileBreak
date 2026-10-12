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
    /// Snapshot of everything the scene needs to redraw itself from the
    /// game's point of view. Supplied by the host through ``liveState``.
    struct LiveState {
        let board: Board
        let selectedTileId: Int?
        let hintedPair: (Int, Int)?

        init(board: Board, selectedTileId: Int?, hintedPair: (Int, Int)?) {
            self.board = board
            self.selectedTileId = selectedTileId
            self.hintedPair = hintedPair
        }
    }

    /// Reads the *live* game state. Set by the host.
    ///
    /// Every rebuild goes through this rather than through the cached
    /// ``currentBoard``. A window resize on iPadOS — Stage Manager,
    /// Split View, a rotation — rebuilds the whole board, and rebuilding
    /// it from a stale copy puts back every tile the player already
    /// matched. Those resurrected nodes are tappable but unknown to
    /// ``GameState``, so every tap comes back `.ignored`: the board
    /// looks alive and answers nothing. Selection and hint highlights
    /// come along for the same reason.
    var liveState: (() -> LiveState)?

    /// Last board we populated. Fallback for ``liveState`` and kept in
    /// step with removals and shuffles so it can never resurrect tiles.
    private var currentBoard: Board?
    /// Scene size the current tile nodes were built for. Guards against
    /// rebuilding for a size we already drew.
    private var lastBuiltSize: CGSize = .zero
    /// Bumped by every size change; a scheduled rebuild only runs if it
    /// is still the newest one.
    private var resizeGeneration: Int = 0
    /// True once the board has been built for a size the view actually
    /// presented, as opposed to the host's placeholder.
    private var hasBuiltForPresentedSize = false
    private var tileSize: CGSize = .zero
    private var origin: CGPoint = .zero
    private var stackLift: CGFloat = 0
    /// Tile the scene is currently drawing as selected. Readable so a
    /// test can assert a rebuild preserves the highlight.
    private(set) var selectedId: Int?
    private var hintedIds: Set<Int> = []
    /// Wide-layout edge reserves (scene space). nil = the stacked phone /
    /// portrait reserves. Changing it rebuilds the board.
    var reserves: BoardMetrics.Reserves? {
        didSet {
            guard reserves != oldValue, hasBuiltForPresentedSize || currentBoard != nil else { return }
            syncToLiveState(force: true)
        }
    }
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
        self.currentBoard = board
        self.lastBuiltSize = size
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
        #if DEBUG
        onNodesRebuilt?()
        #endif
    }

    /// Re-renders existing tile positions (e.g. after a shuffle).
    /// Cheaper than full repopulate because we keep node identities.
    func refreshAfterShuffle(_ board: Board) {
        // Held so a later rebuild (window resize) starts from the board
        // the player is actually looking at.
        currentBoard = board
        // Remove all current nodes; positions/identities change wholesale.
        for node in tileNodes.values { node.removeFromParent() }
        tileNodes.removeAll(keepingCapacity: true)
        nodesByPosition.removeAll(keepingCapacity: true)
        selectedId = nil
        hintedIds.removeAll()
        for placed in board.placedTiles { addTile(placed) }
        applyStackZOrder()
        flashShuffle()
        #if DEBUG
        onNodesRebuilt?()
        #endif
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        guard size != oldSize else { return }
        // The first real size — the SKView handing over its frame right
        // after mount — is applied immediately, so the board is never
        // briefly drawn at the placeholder scale. Everything after that
        // is a resize the player is driving, and gets debounced.
        if hasBuiltForPresentedSize {
            scheduleRebuild()
        } else {
            syncToLiveState()
        }
    }

    /// Coalesces a burst of size changes into one rebuild.
    ///
    /// Dragging a window edge on iPadOS delivers a size change every
    /// frame. Rebuilding ~144 tile nodes per frame pins the main thread
    /// and the board stops answering touches for the length of the
    /// drag; the intermediate sizes are also transient garbage (a
    /// zero-height scene mid-transition builds zero-sized, untappable
    /// tiles). Waiting for the size to settle avoids both.
    private func scheduleRebuild() {
        resizeGeneration &+= 1
        let generation = resizeGeneration
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            guard let self, self.resizeGeneration == generation else { return }
            self.syncToLiveState()
        }
    }

    /// Rebuilds every tile node for the current scene size from the live
    /// game state, restoring selection and hint highlights.
    ///
    /// Critical: we must REBUILD the tile nodes, not just reposition
    /// them. populate() runs while the scene is still at its placeholder
    /// iPhone-default size (390x844 set in GameView before mount); the
    /// resulting TileNodes are sized for that. When the SKView mounts and
    /// .resizeFill triggers didChangeSize with the real (iPad) size,
    /// computeMetrics produces a much bigger tileSize. If we only
    /// repositioned the old nodes, the position spacing would be
    /// iPad-sized but the tile rendering still iPhone-sized — that's the
    /// visible gap between same-layer tiles on iPad.
    ///
    /// - Parameter force: rebuild even if the scene size hasn't changed
    ///   since the last build. Used by the host to re-sync after the app
    ///   comes back to the foreground.
    func syncToLiveState(force: Bool = false) {
        // A degenerate size (mid-transition, or before the view has a
        // real frame) yields zero-size tiles that render nothing and
        // catch no touches. Skip it; a real size always follows.
        guard size.width > 1, size.height > 1 else { return }
        guard force || size != lastBuiltSize else { return }
        let state: LiveState
        if let live = liveState?() {
            state = live
        } else if let board = currentBoard {
            // No host hooked up (previews, tests): fall back to what the
            // scene itself is holding, highlights included.
            let hinted = hintedIds.sorted()
            state = LiveState(
                board: board,
                selectedTileId: selectedId,
                hintedPair: hinted.count == 2 ? (hinted[0], hinted[1]) : nil
            )
        } else {
            return
        }
        populate(with: state.board, theme: theme, faceSet: faceSet)
        setSelection(state.selectedTileId)
        setHinted(state.hintedPair)
        hasBuiltForPresentedSize = true
    }

    /// Sizing lives in ``BoardMetrics`` — a pure value type with no
    /// UIKit or SpriteKit in it — so `BoardMetricsTests` can assert that
    /// every Arcade layout really does render larger tiles than Classic.
    /// That invariant is invisible from a layout's tile count alone and
    /// has been violated before (see BoardMetrics' doc comment).
    private func computeMetrics(for layout: Layout) {
        let metrics = BoardMetrics(
            layout: layout,
            size: size,
            isPad: UIDevice.current.userInterfaceIdiom == .pad,
            reserves: reserves
        )
        tileSize = metrics.tileSize
        stackLift = metrics.stackLift
        origin = metrics.origin
    }

    /// Internal (not private) so tests can check node placement.
    func point(for position: Position) -> CGPoint {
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
            // Keep the fallback board in step with the screen so it can
            // never put a matched tile back during a rebuild.
            _ = currentBoard?.remove(tileId: id)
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

    #if DEBUG
    // MARK: UI-test bridge (Debug only)

    /// Called after every full node rebuild (populate, shuffle refresh,
    /// resize). Lets the UI-test accessibility bridge re-read frames.
    var onNodesRebuilt: (() -> Void)?

    /// Where a tile node currently sits, in scene coordinates.
    struct TileFrame: Equatable {
        let id: Int
        let center: CGPoint
        let size: CGSize
    }

    /// Frames of every tile node on the board. SpriteKit nodes are
    /// invisible to XCUITest, so `-UITestMode` overlays one accessibility
    /// element per tile at these frames (see `TileAccessibilityBridge`).
    func tileFrames() -> [Int: TileFrame] {
        var out: [Int: TileFrame] = [:]
        for (id, node) in tileNodes {
            out[id] = TileFrame(id: id, center: node.position, size: node.tileSize)
        }
        return out
    }
    #endif

    /// Internal (not private) so tests can hit-test without synthesizing UITouch.
    func topTile(at p: CGPoint) -> TileNode? {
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
