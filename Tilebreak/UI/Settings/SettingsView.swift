import SwiftUI

import MillerKit
struct SettingsView: View {
    @Bindable private var settings = GameSettings.shared
    private let store = CollectionStore.shared
    @State private var showCollection = false
    let onShowTutorial: () -> Void

    init(onShowTutorial: @escaping () -> Void = {}) {
        self.onShowTutorial = onShowTutorial
    }

    /// Picking a paid theme or face set while locked opens the sheet instead
    /// of changing the setting.
    private var themeSelection: Binding<Theme.ID> {
        Binding(get: { settings.themeId }, set: { id in
            if store.isUnlocked || CollectionAccess.isFree(id) { settings.themeId = id } else { showCollection = true }
        })
    }

    private var faceSetSelection: Binding<TileFaceSet.ID> {
        Binding(get: { settings.faceSetId }, set: { id in
            if store.isUnlocked || CollectionAccess.isFree(id) { settings.faceSetId = id } else { showCollection = true }
        })
    }

    private func lockedName(_ name: String, locked: Bool) -> String {
        locked ? "\(name) 🔒" : name
    }

    var body: some View {
        ZStack {
            settings.theme.backgroundGradient.ignoresSafeArea()
            Form {
                Section("Mode") {
                    Picker(selection: $settings.mode) {
                        ForEach(GameMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    } label: {
                        Text("Mode")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settings.mode")
                    Text(settings.mode.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings.modeSubtitle")
                }

                Section("Layout") {
                    // Each mode keeps its own board choice, so this picker
                    // shows only the layouts belonging to the active mode.
                    Picker(selection: $settings.activeLayoutId) {
                        ForEach(settings.mode.pickerOrder, id: \.self) { id in
                            Text(LayoutCatalog.displayName(for: id)).tag(id)
                        }
                    } label: {
                        Text("Board shape")
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("settings.layout")
                    Text(LayoutCatalog.tileCountDescription(for: settings.activeLayoutId))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings.layoutCount")
                    if settings.activeLayoutId == settings.mode.randomLayoutId {
                        Text("A new shape is chosen each game.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("settings.layoutNote")
                    } else {
                        Text("Switching starts a fresh game with the new shape.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("settings.layoutNote")
                    }
                }

                Section("Matching rules") {
                    Picker(selection: $settings.rules) {
                        ForEach(MatchRules.allCases) { rule in
                            Text(rule.displayName).tag(rule)
                        }
                    } label: {
                        Text("Variant")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settings.rules")
                    Text(settings.rules.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings.rulesSubtitle")
                }

                Section("Theme") {
                    Picker(selection: themeSelection) {
                        ForEach(Theme.ID.allCases, id: \.self) { id in
                            Text(lockedName(ThemeCatalog.theme(for: id).displayName,
                                            locked: !store.isUnlocked && !CollectionAccess.isFree(id))).tag(id)
                        }
                    } label: {
                        Text("Visual style")
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("settings.themePicker")
                    ThemeSwatchRow(selected: themeSelection, unlocked: store.isUnlocked)
                }

                Section("Tile faces") {
                    Picker(selection: faceSetSelection) {
                        ForEach(TileFaceSet.ID.allCases, id: \.self) { id in
                            Text(lockedName(TileFaceCatalog.set(for: id).displayName,
                                            locked: !store.isUnlocked && !CollectionAccess.isFree(id))).tag(id)
                        }
                    } label: {
                        Text("Face set")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settings.faceSet")
                    Text(TileFaceCatalog.set(for: settings.faceSetId).subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("settings.faceSetSubtitle")
                    FacePreviewRow(faceSetId: settings.faceSetId, theme: settings.theme)
                }

                Section("Tilebreak Collection") {
                    Button {
                        showCollection = true
                    } label: {
                        Label(store.isUnlocked ? "Collection unlocked" : "Unlock the Collection",
                              systemImage: store.isUnlocked ? "checkmark.seal.fill" : "sparkles")
                    }
                    .accessibilityIdentifier("settings.collection")
                    Text("Optional. Three more themes and two more tile face sets. Every board and mode is free.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Feedback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                        .accessibilityIdentifier("settings.haptics")
                    Toggle("Sound effects", isOn: $settings.sfxEnabled)
                        .accessibilityIdentifier("settings.sfx")
                    Toggle("Music", isOn: $settings.musicEnabled)
                        .accessibilityIdentifier("settings.music")
                    Button {
                        Haptics.shared.tileTap()
                        SoundFX.shared.playMatch(combo: 3)
                    } label: {
                        Label("Test sound", systemImage: "speaker.wave.2.fill")
                    }
                    .disabled(!settings.sfxEnabled)
                    .accessibilityIdentifier("settings.testSound")
                }

                Section("Help") {
                    Button {
                        Haptics.shared.tileTap()
                        onShowTutorial()
                    } label: {
                        Label("Show tutorial", systemImage: "questionmark.circle.fill")
                    }
                    .accessibilityIdentifier("settings.showTutorial")
                }

                Section("Privacy") {
                    Label("No ads", systemImage: "checkmark.shield.fill")
                    Label("No tracking", systemImage: "checkmark.shield.fill")
                    Label("No accounts required", systemImage: "checkmark.shield.fill")
                    Label("Plays fully offline", systemImage: "checkmark.shield.fill")
                }

                LoveThisAppSection(app: .tilebreak)
                // Version came from a hand-rolled Info.plist read, and there was
                // no privacy-policy row at all. AboutSection owns both: the
                // version from the app bundle, the policy from the one URL that
                // actually resolves.
                AboutSection(app: .tilebreak)
            }
            .scrollContentBackground(.hidden)
        }
        .sheet(isPresented: $showCollection) { CollectionSheet(isPresented: $showCollection) }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Preview of a few representative tile faces for the chosen face set,
/// rendered on the currently selected theme so it matches the board.
private struct FacePreviewRow: View {
    let faceSetId: TileFaceSet.ID
    let theme: Theme

    /// A small representative sample across suits.
    private let samples: [Tile] = [
        Tile(id: 0, suit: .bamboo, rank: 5),
        Tile(id: 1, suit: .dots, rank: 3),
        Tile(id: 2, suit: .dragons, rank: 1),
        Tile(id: 3, suit: .flowers, rank: 2),
        Tile(id: 4, suit: .seasons, rank: 4)
    ]

    var body: some View {
        let set = TileFaceCatalog.set(for: faceSetId)
        HStack(spacing: 8) {
            ForEach(Array(samples.enumerated()), id: \.offset) { _, tile in
                TileFacePreview(face: set.face(for: tile), theme: theme)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 6)
    }
}

private struct TileFacePreview: View {
    let face: TileFace
    let theme: Theme

    var body: some View {
        let w: CGFloat = 40
        let h: CGFloat = 52
        let corner: CGFloat = 8
        let bevel: CGFloat = h * 0.10
        ZStack(alignment: .top) {
            // Chamfered side wall so settings face-set chips read as
            // real tiles, not flat icons. Colors follow the active theme.
            TileSideShape(depth: bevel, corner: corner)
                .fill(Color(theme.tileBevel))
                .frame(width: w + bevel * TileSideShape.dxRatio,
                       height: h + bevel)
                .offset(x: bevel * TileSideShape.dxRatio / 2)
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(theme.tileFace))
                    .frame(width: w, height: h)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(Color(theme.tileStroke), lineWidth: 1)
                    )
                glyph(faceHeight: h)
            }
            .frame(width: w, height: h)
        }
        .frame(width: w + bevel * TileSideShape.dxRatio, height: h + bevel)
    }

    /// Renders the glyph via the same path as the board so the preview is
    /// accurate: emoji are drawn as a theme-tinted label; SF Symbol and
    /// Classic faces reuse ``TileNode``'s baked image (multicolor +
    /// theme-aware contour).
    @ViewBuilder private func glyph(faceHeight h: CGFloat) -> some View {
        switch face.kind {
        case .text(let s):
            Text(s)
                .font(.system(size: h * 0.54))
                .foregroundStyle(Color(TileNode.glyphColor(face.color, theme: theme)))
        case .symbol:
            previewImage(scale: 0.60, faceHeight: h)
        case .classic:
            previewImage(scale: 0.85, faceHeight: h)
        }
    }

    @ViewBuilder private func previewImage(scale: CGFloat, faceHeight h: CGFloat) -> some View {
        if let img = TileNode.glyphImage(for: face, theme: theme, faceHeight: h) {
            Image(uiImage: img)
                .interpolation(.high)
                .resizable()
                .scaledToFit()
                .frame(height: h * scale)
        }
    }
}

/// Visual row of theme swatches; tap to switch.
private struct ThemeSwatchRow: View {
    @Binding var selected: Theme.ID
    let unlocked: Bool

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Theme.ID.allCases, id: \.self) { id in
                let theme = ThemeCatalog.theme(for: id)
                Button {
                    Haptics.shared.tileTap()
                    selected = id
                } label: {
                    ZStack {
                        Circle()
                            .fill(theme.backgroundGradient)
                            .frame(width: 36, height: 36)
                            .overlay(
                                Circle()
                                    .strokeBorder(theme.accentColor,
                                                  lineWidth: selected == id ? 3 : 1)
                            )
                        if !unlocked && !CollectionAccess.isFree(id) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(theme.accentColor)
                        } else if selected == id {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(theme.accentColor)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(theme.displayName)
                .accessibilityAddTraits(selected == id ? [.isSelected] : [])
                .accessibilityIdentifier("settings.theme.\(id.rawValue)")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
