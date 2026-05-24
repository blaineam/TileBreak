import SwiftUI

struct SettingsView: View {
    @Bindable private var settings = GameSettings.shared
    let onShowTutorial: () -> Void

    init(onShowTutorial: @escaping () -> Void = {}) {
        self.onShowTutorial = onShowTutorial
    }

    var body: some View {
        ZStack {
            settings.theme.backgroundGradient.ignoresSafeArea()
            Form {
                Section("Layout") {
                    Picker(selection: $settings.layoutId) {
                        ForEach(LayoutCatalog.pickerOrder, id: \.self) { id in
                            Text(LayoutCatalog.displayName(for: id)).tag(id)
                        }
                    } label: {
                        Text("Board shape")
                    }
                    .pickerStyle(.menu)
                    if settings.layoutId == .random {
                        Text("A new shape is chosen each game.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Switching starts a fresh game with the new shape.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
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
                    Text(settings.rules.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Theme") {
                    Picker(selection: $settings.themeId) {
                        ForEach(Theme.ID.allCases, id: \.self) { id in
                            Text(ThemeCatalog.theme(for: id).displayName).tag(id)
                        }
                    } label: {
                        Text("Visual style")
                    }
                    .pickerStyle(.menu)
                    ThemeSwatchRow(selected: $settings.themeId)
                }

                Section("Tile faces") {
                    Picker(selection: $settings.faceSetId) {
                        ForEach(TileFaceSet.ID.allCases, id: \.self) { id in
                            Text(TileFaceCatalog.set(for: id).displayName).tag(id)
                        }
                    } label: {
                        Text("Face set")
                    }
                    .pickerStyle(.segmented)
                    Text(TileFaceCatalog.set(for: settings.faceSetId).subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    FacePreviewRow(faceSetId: settings.faceSetId)
                }

                Section("Feedback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    Toggle("Sound effects", isOn: $settings.sfxEnabled)
                    Toggle("Music", isOn: $settings.musicEnabled)
                    Button {
                        Haptics.shared.tileTap()
                        SoundFX.shared.playMatch(combo: 3)
                    } label: {
                        Label("Test sound", systemImage: "speaker.wave.2.fill")
                    }
                    .disabled(!settings.sfxEnabled)
                }

                Section("Help") {
                    Button {
                        Haptics.shared.tileTap()
                        onShowTutorial()
                    } label: {
                        Label("Show tutorial", systemImage: "questionmark.circle.fill")
                    }
                }

                Section("Privacy") {
                    Label("No ads", systemImage: "checkmark.shield.fill")
                    Label("No tracking", systemImage: "checkmark.shield.fill")
                    Label("No accounts required", systemImage: "checkmark.shield.fill")
                    Label("Plays fully offline", systemImage: "checkmark.shield.fill")
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appVersion: String {
        let bundle = Bundle.main
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
    }
}

/// Preview of a few representative tile faces for the chosen face set.
private struct FacePreviewRow: View {
    let faceSetId: TileFaceSet.ID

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
                TileFacePreview(face: set.face(for: tile))
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 6)
    }
}

private struct TileFacePreview: View {
    let face: TileFace

    var body: some View {
        let w: CGFloat = 40
        let h: CGFloat = 52
        let corner: CGFloat = 8
        let bevel: CGFloat = h * 0.10
        ZStack(alignment: .top) {
            // Chamfered side wall so settings face-set chips read as
            // real tiles, not flat icons.
            TileSideShape(depth: bevel, corner: corner)
                .fill(Color(red: 0.78, green: 0.74, blue: 0.65))
                .frame(width: w + bevel * TileSideShape.dxRatio,
                       height: h + bevel)
                .offset(x: bevel * TileSideShape.dxRatio / 2)
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Color(red: 0.97, green: 0.95, blue: 0.88))
                    .frame(width: w, height: h)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(.black.opacity(0.25), lineWidth: 1)
                    )
                switch face.kind {
                case .text(let s):
                    Text(s)
                        .font(.system(size: 28))
                        .foregroundStyle(Color(face.color))
                case .symbol(let name):
                    Image(systemName: name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(face.color))
                case .classic(let tile):
                    Image(uiImage: ClassicTileRenderer.image(for: tile, height: 44))
                        .interpolation(.high)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 38)
                }
            }
            .frame(width: w, height: h)
        }
        .frame(width: w + bevel * TileSideShape.dxRatio, height: h + bevel)
    }
}

/// Visual row of theme swatches; tap to switch.
private struct ThemeSwatchRow: View {
    @Binding var selected: Theme.ID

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
                        if selected == id {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(theme.accentColor)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack { SettingsView() }
}
