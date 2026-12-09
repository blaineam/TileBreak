import SwiftUI
import SpriteKit
import UIKit

/// The shared board: the app's SpriteKit `BoardScene` driven by a `CrossPlaySession`,
/// a live scoreboard for every player (iOS or web), and a result card.
struct FriendsPlayView: View {
    @Bindable var model: CrossPlayModel
    var onLeave: () -> Void

    @State private var scene = BoardScene()
    @State private var cleared = false
    @Bindable private var settings = GameSettings.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var session: CrossPlaySession { model.session }
    private var game: SeededGame? { session.game }
    static let accent = Color(red: 0.20, green: 0.55, blue: 0.85)
    static let accent2 = Color(red: 0.42, green: 0.36, blue: 0.90)

    var body: some View {
        let _ = session.revision   // re-render on every session change
        ZStack {
            settings.theme.backgroundGradient.ignoresSafeArea()
            SpriteView(scene: scene, options: [.ignoresSiblingOrder, .allowsTransparency]).ignoresSafeArea()
            VStack(spacing: 10) {
                topBar
                hud
                scoreboard
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 14)

            if model.lobby.state != .connected && model.lobby.state != .idle {
                banner("Reconnecting…", "wifi.exclamationmark")
            }
            if let g = game, g.didWin || g.didDeadlock { resultCard(g) }
        }
        .background(GeometryReader { proxy in
            Color.clear
                .onAppear { applyReserves(proxy.safeAreaInsets) }
                .onChange(of: proxy.safeAreaInsets) { _, i in applyReserves(i) }
        })
        .onAppear(perform: setup)
        .onChange(of: session.revision) { _, _ in
            scene.inputEnabled = (game.map { !$0.isOver } ?? false)
            if game?.didWin == true, !cleared { cleared = true; Haptics.shared.win(); SoundFX.shared.playWin(); scene.playWinConfetti() }
            if game?.didWin != true { cleared = false }
        }
        .navigationBarBackButtonHidden(true)
    }

    // MARK: pieces

    private var topBar: some View {
        HStack {
            Button(action: onLeave) {
                Label("Leave", systemImage: "xmark").font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.black.opacity(0.45), in: Capsule())
            }
            .accessibilityIdentifier("friends.leave")
            Spacer()
            Text(session.mode == .coop ? LocalizedStringKey("Co-op") : LocalizedStringKey("Race"))
                .font(.footnote.weight(.bold)).textCase(.uppercase).tracking(1)
                .foregroundStyle(LinearGradient(colors: [Self.accent, Self.accent2], startPoint: .leading, endPoint: .trailing))
        }
        .foregroundStyle(.white)
    }

    private var hud: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            HStack(spacing: 12) {
                stat("Time", fmt(finishedMs ?? session.elapsedMs()), id: "friends.time")
                stat("Score", "\(game?.score ?? 0)", id: "friends.score")
                stat("Combo", (game?.combo ?? 0) > 0 ? "x\(game?.combo ?? 0)" : "—", id: "friends.combo")
                stat("Left", "\(game?.remaining ?? 0)", id: "friends.left")
            }
            .padding(.vertical, 10).padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.black.opacity(0.45))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.08))))
        }
    }

    /// Frozen finish time for the local board, so the HUD stops once it is over.
    private var finishedMs: UInt64? {
        guard let g = game, g.isOver, session.mode == .race else { return nil }
        return session.progress[session.meId].map { UInt64(max(0, $0.time)) }
    }

    private func stat(_ label: LocalizedStringKey, _ value: String, id: String) -> some View {
        VStack(spacing: 2) {
            Text(label).textCase(.uppercase).font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.5)).tracking(0.8)
            Text(value).font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white).contentTransition(.numericText())
                .accessibilityIdentifier(id)
        }.frame(maxWidth: .infinity)
    }

    /// Every player, web guests included: pairs cleared (co-op) or progress (race).
    private var scoreboard: some View {
        VStack(spacing: 6) {
            if session.mode == .coop {
                ForEach(model.lobby.peers) { p in
                    row(name: p.name, me: p.id == model.lobby.myId, trailing: Text("\(session.counts[p.id] ?? 0) pairs"),
                        fraction: nil, tint: Self.accent)
                }
            } else {
                let total = Double(game?.startingTiles ?? 1)
                ForEach(raceRows) { r in
                    let pr = r.progress
                    row(name: model.name(for: r.id), me: r.id == model.lobby.myId,
                        trailing: pr.won ? Text("Cleared \(fmt(UInt64(max(0, pr.time))))")
                            : pr.deadlocked ? Text("Stuck") : Text("\(pr.remaining) left"),
                        fraction: 1 - Double(pr.remaining) / total, tint: pr.won ? .green : Self.accent2)
                }
            }
        }
        .accessibilityIdentifier("friends.scoreboard")
    }

    /// Standings, with players who haven't moved yet shown at the full board.
    private var raceRows: [CrossPlaySession.Row] {
        var rows = session.standings()
        let start = game?.startingTiles ?? 0
        for p in model.lobby.peers where !rows.contains(where: { $0.id == p.id }) {
            rows.append(.init(id: p.id, progress: .init(remaining: start, score: 0, matches: 0, won: false, deadlocked: false, time: 0)))
        }
        if let me = model.lobby.myId, let g = game, !rows.contains(where: { $0.id == me }) {
            rows.append(.init(id: me, progress: .init(remaining: g.remaining, score: g.score, matches: g.matches,
                                                      won: g.didWin, deadlocked: g.didDeadlock, time: 0)))
        }
        // The local row always reflects the live board, not the last message.
        if let me = model.lobby.myId, let g = game, let i = rows.firstIndex(where: { $0.id == me }) {
            let t = session.progress[me]?.time ?? Int(session.elapsedMs())
            rows[i].progress = .init(remaining: g.remaining, score: g.score, matches: g.matches,
                                     won: g.didWin, deadlocked: g.didDeadlock, time: t)
        }
        let live = Set(model.lobby.peers.map(\.id))
        return rows.filter { live.contains($0.id) }.sorted { a, b in
            let x = a.progress, y = b.progress
            if x.won != y.won { return x.won }
            if x.won { return x.time < y.time }
            return x.remaining != y.remaining ? x.remaining < y.remaining : x.score > y.score
        }
    }

    private func row(name: String, me: Bool, trailing: Text, fraction: Double?, tint: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(tint).frame(width: 8, height: 8)
            Text(verbatim: me ? "\(name) ✓" : name).font(.footnote.weight(me ? .bold : .medium)).lineLimit(1)
            Spacer(minLength: 6)
            trailing.font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(alignment: .leading) {
            GeometryReader { geo in
                if let fraction { RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.28))
                    .frame(width: geo.size.width * max(0, min(1, fraction))) }
            }
        }
        .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
        .animation(reduceMotion ? nil : .snappy, value: fraction)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            toolButton("Hint", "lightbulb.fill", "-\(ScoreEngine.hintPenalty)", id: "friends.hint",
                       disabled: game?.isOver ?? true) { session.act(.hint) }
            toolButton("Undo", "arrow.uturn.backward", "-\(ScoreEngine.undoPenalty)", id: "friends.undo",
                       disabled: !(game?.canUndo ?? false)) { session.act(.undo) }
            toolButton("Shuffle", "shuffle", "-\(ScoreEngine.shufflePenalty)", id: "friends.shuffle",
                       disabled: game?.isOver ?? true) { session.act(.shuffle) }
        }
    }

    private func toolButton(_ title: LocalizedStringKey, _ icon: String, _ badge: String, id: String,
                            disabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.shared.tileTap(); action()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .bold, design: .rounded))
                Text(verbatim: badge).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity).padding(.vertical, 9)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(.white).opacity(disabled ? 0.4 : 1)
        }
        .buttonStyle(.plain).disabled(disabled)
        .accessibilityIdentifier(id)
    }

    private func banner(_ key: LocalizedStringKey, _ icon: String) -> some View {
        VStack {
            Label(key, systemImage: icon).font(.footnote.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.black.opacity(0.7), in: Capsule()).foregroundStyle(.white)
            Spacer()
        }.padding(.top, 52).allowsHitTesting(false)
    }

    // MARK: result

    private func resultCard(_ g: SeededGame) -> some View {
        let race = session.mode == .race
        let rows = race ? raceRows : []
        let allDone = race && !rows.isEmpty && rows.allSatisfy { $0.progress.won || $0.progress.deadlocked }
        let iWon = race && rows.first?.id == model.lobby.myId && g.didWin
        return ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(title(g, race: race, iWon: iWon)).font(.title2.bold()).multilineTextAlignment(.center)
                Text("Score \(g.score) · \(fmt(finishedMs ?? session.elapsedMs()))")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                VStack(spacing: 6) {
                    if race {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                            HStack {
                                Text(verbatim: "\(i + 1). \(model.name(for: r.id))").font(.footnote.weight(.medium)).lineLimit(1)
                                Spacer()
                                (r.progress.won ? Text(verbatim: fmt(UInt64(max(0, r.progress.time)))) : Text("\(r.progress.remaining) left"))
                                    .font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                            }
                        }
                    } else {
                        ForEach(model.lobby.peers) { p in
                            HStack {
                                Text(verbatim: p.name).font(.footnote.weight(.medium)).lineLimit(1)
                                Spacer()
                                Text("\(session.counts[p.id] ?? 0) pairs").font(.footnote.monospacedDigit())
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                        }
                    }
                }
                .padding(12).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                if race && !allDone && !g.didDeadlock {
                    Text("Waiting for the others…").font(.footnote).foregroundStyle(.white.opacity(0.6))
                }
                if g.didDeadlock && !g.didWin {
                    Button { session.act(.rescue) } label: {
                        Label("Shuffle to keep going", systemImage: "shuffle").frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.borderedProminent).tint(Self.accent)
                    .accessibilityIdentifier("friends.rescue")
                }
                if model.lobby.isHost && (g.didWin || !race || allDone) {
                    Button { model.playAgain() } label: {
                        Text(race ? LocalizedStringKey("New race") : LocalizedStringKey("Play again"))
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.borderedProminent).tint(Self.accent)
                    .accessibilityIdentifier("friends.again")
                } else if !model.lobby.isHost && (g.didWin || allDone) {
                    Text("Waiting for the host…").font(.footnote).foregroundStyle(.white.opacity(0.6))
                }
                Button("Leave", action: onLeave).foregroundStyle(.white.opacity(0.8))
                    .accessibilityIdentifier("friends.resultLeave")
            }
            .foregroundStyle(.white)
            .padding(20).frame(maxWidth: 380)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(white: 0.1).opacity(0.96)))
            .padding(24)
        }
        .transition(.opacity)
    }

    private func title(_ g: SeededGame, race: Bool, iWon: Bool) -> LocalizedStringKey {
        if g.didDeadlock && !g.didWin { return "No moves left" }
        if race { return iWon ? "You won the race!" : "Cleared!" }
        return "Cleared together!"
    }

    // MARK: scene wiring

    private func fmt(_ ms: UInt64) -> String {
        let s = Int(ms / 1000)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Keep the board clear of the top bar + HUD + scoreboard above it and the
    /// controls below (the scene itself runs full-bleed under them).
    private func applyReserves(_ insets: EdgeInsets) {
        scene.reserves = BoardMetrics.Reserves(top: insets.top + 190, leading: 8,
                                               bottom: insets.bottom + 100, trailing: 8)
    }

    private func setup() {
        if scene.size.width < 2 || scene.size.height < 2 { scene.size = CGSize(width: 390, height: 844) }
        scene.scaleMode = .resizeFill
        scene.liveState = { [weak model] in
            guard let s = model?.session, let g = s.game else {
                return BoardScene.LiveState(board: Board(layout: LayoutCatalog.garden, tiles: [:]), selectedTileId: nil, hintedPair: nil)
            }
            return BoardScene.LiveState(board: g.board, selectedTileId: s.mode == .coop ? s.coopSelection : g.selected,
                                        hintedPair: g.hinted)
        }
        scene.onTap = { [weak model, weak scene = self.scene] id in
            guard let s = model?.session else { return .ignored }
            let out = s.tap(id)
            if s.mode == .coop, s.coopSelection == nil, case .ignored = out { scene?.setSelection(nil) }
            return out
        }
        scene.onMatchScored = { [weak model] _, _ in model?.session.game?.lastAward ?? 0 }
        model.playEvent = { [weak model, weak scene = self.scene] e in
            guard let model else { return }
            let s: CrossPlaySession = model.session
            switch e {
            case .start:
                if let g = s.game { scene?.populate(with: g.board, theme: GameSettings.shared.theme, faceSet: GameSettings.shared.faceSet) }
                scene?.inputEnabled = true
            case .apply(let by, let op, let a, let b):
                self.apply(op: op, by: by, a: a, b: b, session: s)
            case .local(let act, _):
                switch act {
                case .hint: scene?.setHinted(s.game?.hinted)
                case .shuffle, .rescue: if let g = s.game { scene?.refreshAfterShuffle(g.board) }
                case .undo: scene?.syncToLiveState(force: true)
                default: break
                }
            case .resync: scene?.syncToLiveState(force: true)
            case .progress: break
            }
            if let sel = s.mode == .coop ? s.coopSelection : nil { scene?.setSelection(sel) }
        }
        scene.populate(with: game?.board ?? Board(layout: LayoutCatalog.garden, tiles: [:]),
                       theme: settings.theme, faceSet: settings.faceSet)
        scene.inputEnabled = !(game?.isOver ?? true)
    }

    /// Replays a co-op move (ours or anyone's) on the scene.
    private func apply(op: String, by: Int, a: Int?, b: Int?, session s: CrossPlaySession) {
        guard let g = s.game else { return }
        switch op {
        case "match":
            if let a, let b {
                let award = g.lastAward
                scene.removeMatched(firstId: a, secondId: b, comboLevel: min(8, max(1, award / 250)), award: award)
                scene.setHinted(nil)
                Haptics.shared.match(); SoundFX.shared.playMatch(combo: min(8, max(1, award / 250)))
            }
        case "hint": scene.setHinted(g.hinted)
        case "shuffle", "rescue": scene.refreshAfterShuffle(g.board)
        default: scene.syncToLiveState(force: true)
        }
    }
}
