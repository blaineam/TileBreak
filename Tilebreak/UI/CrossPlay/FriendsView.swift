import SwiftUI
import TetherKit

/// "Play with friends": host a lobby (link / QR) or join with a code, then play
/// the same seeded board together, co-op or racing, with anyone on iOS or in a
/// browser. Game Center leaderboards and achievements are separate and untouched.
struct FriendsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = CrossPlayModel()
    @State private var paywall: PaywallRequest?
    private let store = CollectionStore.shared
    @State private var nameText: String = UserDefaults.standard.string(forKey: CrossPlayModel.nameKey) ?? ""

    var body: some View {
        ZStack {
            switch model.phase {
            case .lobby:
                if !model.isOnline && !model.lobby.isConnected { offline } else { lobbyScreen }
            case .playing:
                FriendsPlayView(model: model, onLeave: close)
            }
        }
        .background(Color(white: 0.05).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { model.begin() }
        .onChange(of: model.lobby.myId) { _, _ in model.identityChanged() }
        .onChange(of: model.lobby.hostId) { _, _ in model.identityChanged() }
        .onChange(of: model.lobby.peers) { _, _ in model.rosterChanged() }
        .onChange(of: model.lobby.state) { _, _ in model.connectionChanged() }
        .interactiveDismissDisabled(model.phase != .lobby)
        .sheet(item: $paywall) { PaywallSheet(focus: $0.focus) }
    }

    private func close() {
        Task { await model.leave(); dismiss() }
    }

    private var lobbyScreen: some View {
        ZStack(alignment: .topLeading) {
            LobbyView(lobby: model.lobby, minimumPlayers: 2) { model.hostStart() }
                .safeAreaInset(edge: .bottom, spacing: 0) { options }
            Button(action: close) {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary).padding(16)
            }
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("friends.close")
        }
    }

    /// Name for everyone; game options once you are the host of a live lobby.
    private var options: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "person.fill").foregroundStyle(.secondary)
                TextField("Your name", text: $nameText)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onChange(of: nameText) { _, v in model.saveName(String(v.prefix(16))) }
                    .accessibilityIdentifier("friends.name")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))

            if model.lobby.isHost && model.lobby.code != nil {
                Picker("Mode", selection: $model.mode) {
                    Text("Co-op").tag(CrossPlayMode.coop)
                    Text("Race").tag(CrossPlayMode.race)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("friends.mode")
                Text(model.mode == .coop ? LocalizedStringKey("One shared board. Clear it together.")
                                         : LocalizedStringKey("Same board for everyone. First to clear wins."))
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Menu {
                        Picker("Style", selection: Binding(get: { model.gameMode }, set: { model.selectMode($0) })) {
                            ForEach(GameMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                        }
                        // The host picks only boards they have; guests play any of them.
                        Picker("Layout", selection: Binding(
                            get: { model.layoutChoice },
                            set: { if store.access.allows($0) { model.layoutChoice = $0 } else { paywall = .fullGame } })) {
                            ForEach(model.layoutChoices, id: \.self) { id in
                                if store.access.allows(id) {
                                    Text(LayoutCatalog.displayName(for: id)).tag(id)
                                } else {
                                    Label(LayoutCatalog.displayName(for: id), systemImage: "lock.fill").tag(id)
                                }
                            }
                        }
                    } label: {
                        chip(model.gameMode.displayName + " · " + LayoutCatalog.displayName(for: model.layoutChoice),
                             "square.grid.3x3.fill")
                    }
                    .accessibilityIdentifier("friends.layout")
                    Menu {
                        Picker("Rules", selection: $model.rules) {
                            ForEach(MatchRules.allCases) { Text($0.displayName).tag($0) }
                        }
                    } label: { chip(model.rules.displayName, "checkmark.seal.fill") }
                    .accessibilityIdentifier("friends.rules")
                }
                if model.startFailed {
                    Label("Couldn't deal that board. Try another layout.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.red.opacity(0.9))
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
        .frame(maxWidth: 520)
        .background(.ultraThinMaterial)
    }

    private func chip(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).font(.footnote.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white.opacity(0.09), in: Capsule())
            .foregroundStyle(.white)
    }

    /// The rest of the app is offline-capable; only this mode needs a network.
    private var offline: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.slash").font(.system(size: 44, weight: .semibold)).foregroundStyle(.secondary)
            Text("You're offline").font(.title2.weight(.bold))
            Text("Play with friends needs an internet connection. Everything else in Tilebreak still works offline.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Close", action: close).buttonStyle(.borderedProminent).padding(.top, 8)
                .accessibilityIdentifier("friends.offlineClose")
        }
        .padding(32)
        .accessibilityIdentifier("friends.offline")
    }
}
