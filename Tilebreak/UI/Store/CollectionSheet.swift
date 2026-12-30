//
//  CollectionSheet.swift
//  Tilebreak
//
//  The one place Tilebreak asks for money, designed as a small store that
//  looks like the game: the table behind it takes the colours of the pack
//  you are looking at, every pack previews its real boards drawn with its
//  own tiles, and "Hear it" plays that pack's music. Packs are $1.99-class
//  one-time purchases (prices come from StoreKit only), plus the Complete
//  Collection, one free pick, the way to Player Won, restore, offer codes and
//  the honest optional-support note.
//

import MillerSuite
import SwiftUI
import StoreKit

struct CollectionSheet: View {
    @Binding var isPresented: Bool
    private let store: CollectionStore

    @State private var selected: String
    private let forcedRegular: Bool?

    init(isPresented: Binding<Bool>, store: CollectionStore = .shared,
         initialSelection: String? = nil, forceRegular: Bool? = nil) {
        _isPresented = isPresented
        self.store = store
        self.forcedRegular = forceRegular
        _selected = State(initialValue: initialSelection ?? store.shippedPacks.first ?? "")
    }

    @State private var showPlans = false
    @State private var layoutIndex = 0
    @State private var hearing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var slugs: [String] { store.shippedPacks }
    private var theme: Theme { PackThemes.theme(for: .pack(selected)) ?? ThemeCatalog.ivory }
    private var regular: Bool { forcedRegular ?? (sizeClass == .regular) }

    var body: some View {
        ZStack {
            tableBackground
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if regular {
                        HStack(alignment: .top, spacing: 28) {
                            VStack(spacing: 22) { hero; selector }.frame(maxWidth: 360)
                            stage
                        }
                    } else {
                        hero
                        stage
                        selector
                    }
                    if store.suitePlansAvailable || store.bundleActive { plansCard }
                    footer
                }
                .padding(.horizontal, regular ? 40 : 18)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .preferredColorScheme(.dark)
        .tint(theme.accentColor)
        .task { await store.refresh() }
        .onChange(of: selected) { _, _ in
            layoutIndex = 0
            if hearing { MusicEngine.shared.preview(theme: theme) }
        }
        .onDisappear { stopHearing() }
        .sheet(isPresented: $showPlans) { SuitePlansSheet(store: store) }
    }

    // MARK: Player Won

    private var plansCard: some View {
        Button {
            Haptics.shared.tileTap()
            stopHearing()
            showPlans = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: store.bundleActive ? "checkmark.seal.fill" : "square.stack.3d.up.fill")
                    .font(.title2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Player Won and Ultimate")
                        .font(.headline)
                    Text(store.bundleActive
                         ? String(localized: "Your plan is active: every pack is unlocked")
                         : String(localized: "Every pack, here and in the other Player Won games. See the plans."))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
            }
            .padding(16)
            .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("CollectionPlansButton")
    }

    // MARK: Background

    private var tableBackground: some View {
        ZStack {
            theme.backgroundGradient
            RadialGradient(colors: [theme.accentColor.opacity(0.22), .clear],
                           center: .top, startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: selected)
    }

    private var closeButton: some View {
        Button { stopHearing(); isPresented = false } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.bold))
                .padding(12)
                .background(.ultraThinMaterial, in: Circle())
        }
        .foregroundStyle(.white)
        .padding(14)
        .accessibilityLabel("Done")
        .accessibilityIdentifier("CollectionDoneButton")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Layout Packs")
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("CollectionTitle")
            Text("Themed board shapes. Everything already in Tilebreak stays included.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            Text("Each pack also adds a matching table theme and music.")
                .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                .accessibilityIdentifier("CollectionThemeNote")
            if store.freeClaim == nil && !store.bundleActive {
                Label("Choose your free pack: pick any one below and it is yours.", systemImage: "gift.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(theme.accentColor.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(theme.accentColor.opacity(0.6), lineWidth: 1))
                    .padding(.top, 4)
                    .accessibilityIdentifier("CollectionFreeClaimHint")
            }
        }
        .padding(.trailing, 44)
    }

    // MARK: Complete Collection hero

    private var collectionPrice: String? { store.displayPrice(for: CollectionAccess.collectionProductID) }

    /// Savings versus buying every pack separately, from real StoreKit prices.
    private var savings: String? {
        guard let bundle = store.amount(for: CollectionAccess.collectionProductID) else { return nil }
        let sold = slugs.filter { !CollectionAccess.includedSlugs.contains($0) }
        let singles = sold.compactMap { store.amount(for: CollectionAccess.productID(forPack: $0)) }
        guard singles.count == sold.count, !singles.isEmpty else { return nil }
        let diff = singles.reduce(0, +) - bundle
        guard diff > 0 else { return nil }
        return store.format(diff)
    }

    private var layoutCount: Int {
        slugs.reduce(0) { $0 + (PackCatalog.shared.pack(slug: $1)?.layouts.count ?? 0) }
    }

    private var hero: some View {
        let themes = PackThemes.all
        let accents = themes.map(\.accentColor)
        // One tile per pack, fanned around the middle however many there are.
        let mid = Double(themes.count - 1) / 2
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: themes.count > 6 ? -13 : -10) {
                ForEach(Array(themes.enumerated()), id: \.offset) { i, t in
                    let lean = (Double(i) - mid) / max(mid, 1)
                    tileGlyph(t)
                        .rotationEffect(.degrees(lean * 18))
                        .offset(y: abs(lean) * 6)
                }
            }
            .accessibilityHidden(true)
            Text("Complete Collection")
                .font(.system(.title2, design: .rounded, weight: .heavy))
            Text("All \(slugs.count) packs · \(layoutCount) layouts")
                .font(.subheadline).foregroundStyle(.white.opacity(0.85))
            Text("Includes every pack we add later, at no extra cost.")
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("CollectionFuturePromise")
            if store.ownsCompleteCollection {
                Label("Complete Collection is unlocked", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .accessibilityIdentifier("CollectionUnlocked")
            } else {
                HStack {
                    Button {
                        Haptics.shared.tileTap()
                        Task { await store.buyCompleteCollection() }
                    } label: {
                        Text(collectionPrice.map { String(localized: "Get it all for \($0)") }
                             ?? String(localized: "Complete Collection"))
                            .font(.headline)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .background(.white, in: Capsule())
                            .foregroundStyle(.black)
                    }
                    .disabled(store.isWorking || collectionPrice == nil)
                    .accessibilityIdentifier("CollectionBuyButton")
                    if let savings {
                        Text("Save \(savings)")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.35), in: Capsule())
                            .accessibilityIdentifier("CollectionSavings")
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: accents.map { $0.opacity(0.55) },
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(.black.opacity(0.35)))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1))
        }
        .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
        .accessibilityElement(children: .contain)
    }

    private func tileGlyph(_ t: Theme) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color(t.tileFace))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color(t.tileStroke), lineWidth: 1.5))
            .overlay(Circle().fill(t.accentColor).frame(width: 9, height: 9))
            .frame(width: 34, height: 44)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }

    // MARK: Selected pack stage

    private var pack: PackDef? { PackCatalog.shared.pack(slug: selected) }
    private var unlocked: Bool { store.isUnlocked(pack: selected) }

    private var stage: some View {
        VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Color(theme.backgroundMid), Color(theme.backgroundBottom)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(theme.accentColor.opacity(0.45), lineWidth: 1.5))
                if let def = currentLayout {
                    LayoutThumbnail(positions: def.positions, theme: theme)
                        .padding(18)
                        .id(def.id)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .saturation(unlocked ? 1 : 0.8)
                }
                if !unlocked {
                    Label("Preview", systemImage: "lock.fill")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(14)
                        .accessibilityLabel("Locked preview")
                }
            }
            .frame(height: regular ? 440 : 300)
            .animation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2), value: layoutIndex)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(currentLayout?.name ?? "")

            if let pack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(pack.layouts.enumerated()), id: \.offset) { i, def in
                            Button {
                                Haptics.shared.tileTap()
                                layoutIndex = i
                            } label: {
                                VStack(spacing: 4) {
                                    LayoutThumbnail(positions: def.positions, theme: theme)
                                        .frame(width: 64, height: 72)
                                        .padding(6)
                                        .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .strokeBorder(i == layoutIndex ? theme.accentColor : .clear, lineWidth: 2))
                                    Text(def.name).font(.caption2).lineLimit(1)
                                        .frame(width: 76)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(def.name)
                            .accessibilityAddTraits(i == layoutIndex ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack?.name ?? selected.capitalized)
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .contentTransition(.opacity)
                    Text("\(pack?.layouts.count ?? 0) layouts")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                Button { toggleHearing() } label: {
                    Label(hearing ? "Stop" : "Hear it", systemImage: hearing ? "stop.fill" : "waveform")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .symbolEffect(.variableColor.iterative, isActive: hearing)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("CollectionHearButton")
            }
            purchaseRow
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("CollectionPack.\(selected)")
    }

    private var currentLayout: PackLayoutDef? {
        guard let pack, !pack.layouts.isEmpty else { return nil }
        return pack.layouts[min(layoutIndex, pack.layouts.count - 1)]
    }

    @ViewBuilder
    private var purchaseRow: some View {
        let price = store.displayPrice(for: CollectionAccess.productID(forPack: selected))
        if unlocked {
            HStack {
                Label("Unlocked", systemImage: "checkmark.circle.fill").font(.headline)
                Spacer()
                Button("Use this theme") {
                    Haptics.shared.match()
                    GameSettings.shared.themeId = .pack(selected)
                }
                .font(.headline)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(theme.accentColor, in: Capsule())
                .foregroundStyle(Color(theme.textOnAccent))
                .accessibilityIdentifier("CollectionUseTheme")
            }
        } else if store.freeClaim == nil {
            Button {
                Haptics.shared.win()
                _ = store.claimFreePack(selected)
            } label: { ctaLabel("Take this one free") }
            .buttonStyle(.plain)
            .accessibilityIdentifier("CollectionFree.\(selected)")
        } else {
            Button {
                Haptics.shared.tileTap()
                Task { await store.buy(pack: selected) }
            } label: { ctaLabel(price ?? "…") }
            .buttonStyle(.plain)
            .disabled(store.isWorking || price == nil)
            .accessibilityIdentifier("CollectionBuy.\(selected)")
        }
    }

    private func ctaLabel(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(theme.accentColor, in: Capsule())
            .foregroundStyle(Color(theme.textOnAccent))
            .shadow(color: theme.accentColor.opacity(0.45), radius: 14, y: 6)
    }

    // MARK: Pack selector

    private var selector: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: regular ? 150 : 104), spacing: 12)], spacing: 12) {
            ForEach(slugs, id: \.self) { slug in
                let t = PackThemes.theme(for: .pack(slug)) ?? ThemeCatalog.ivory
                let first = PackCatalog.shared.pack(slug: slug)?.layouts.first
                Button {
                    Haptics.shared.tileTap()
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.25)) { selected = slug }
                } label: {
                    VStack(spacing: 6) {
                        ZStack(alignment: .topTrailing) {
                            if let first { LayoutThumbnail(positions: first.positions, theme: t).frame(height: 70) }
                            Image(systemName: store.isUnlocked(pack: slug) ? "checkmark.circle.fill" : "lock.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(store.isUnlocked(pack: slug) ? t.accentColor : .white.opacity(0.7))
                        }
                        Text(PackCatalog.shared.pack(slug: slug)?.name ?? slug.capitalized)
                            .font(.footnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [Color(t.backgroundMid), Color(t.backgroundBottom)],
                                               startPoint: .top, endPoint: .bottom),
                               in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(slug == selected ? t.accentColor : .white.opacity(0.12),
                                      lineWidth: slug == selected ? 2.5 : 1))
                    .scaleEffect(slug == selected ? 1.03 : 1)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityAddTraits(slug == selected ? .isSelected : [])
                .accessibilityIdentifier("CollectionCard.\(slug)")
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 12) {
            Button("Restore Purchase") { Task { await store.restore() } }
                .font(.subheadline.weight(.semibold))
                .disabled(store.isWorking)
                .accessibilityIdentifier("CollectionRestoreButton")
            if SuiteOfferCode.isSupported {
                Button("Redeem offer code") { Task { await SuiteOfferCode.present() } }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("CollectionRedeemOfferCode")
            }
            Text("One-time purchases, yours on every device signed in to your Apple Account. No subscription is needed.")
                .font(.footnote).foregroundStyle(.white.opacity(0.7))
            Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the free app stays free either way.")
                .font(.footnote).foregroundStyle(.white.opacity(0.7))
                .accessibilityIdentifier("CollectionSupportNote")
            HStack(spacing: 18) {
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    .accessibilityIdentifier("CollectionTermsLink")
                Link("Privacy Policy", destination: URL(string: "https://wemiller.com/privacy/")!)
                    .accessibilityIdentifier("CollectionPrivacyLink")
            }
            .font(.footnote.weight(.semibold))
            if let message = store.message {
                Text(message).font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: Audition

    private func toggleHearing() {
        Haptics.shared.tileTap()
        if hearing { stopHearing() } else {
            hearing = true
            MusicEngine.shared.preview(theme: theme)
        }
    }

    private func stopHearing() {
        guard hearing else { return }
        hearing = false
        MusicEngine.shared.endPreview()
    }
}

/// A silhouette of a layout. With a theme it draws real tiles (face, bevel
/// edge, stroke) in that theme's colours; without, a flat white preview.
struct LayoutThumbnail: View {
    let positions: [Position]
    var theme: Theme? = nil

    var body: some View {
        Canvas { ctx, size in
            guard let maxX = positions.map(\.x).max(), let maxY = positions.map(\.y).max() else { return }
            let cols = CGFloat(maxX + 2), rows = CGFloat(maxY + 2)
            let unit = min(size.width / cols, size.height / rows)
            let ox = (size.width - cols * unit) / 2, oy = (size.height - rows * unit) / 2
            for p in positions.sorted(by: { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }) {
                let inset = unit * 0.08
                let lift = CGFloat(p.z) * unit * 0.12
                let rect = CGRect(x: ox + CGFloat(p.x) * unit + inset - lift,
                                  y: oy + CGFloat(p.y) * unit + inset - lift,
                                  width: unit * 2 - inset * 2, height: unit * 2 - inset * 2)
                let path = Path(roundedRect: rect, cornerRadius: unit * 0.3)
                if let theme {
                    let edge = Path(roundedRect: rect.offsetBy(dx: unit * 0.05, dy: unit * 0.1),
                                    cornerRadius: unit * 0.3)
                    ctx.fill(edge, with: .color(Color(theme.tileBevel)))
                    ctx.fill(path, with: .color(Color(theme.tileFace)))
                    ctx.stroke(path, with: .color(Color(theme.tileStroke)), lineWidth: max(0.5, unit * 0.04))
                    let dot = CGRect(x: rect.midX - unit * 0.22, y: rect.midY - unit * 0.22,
                                     width: unit * 0.44, height: unit * 0.44)
                    ctx.fill(Path(ellipseIn: dot), with: .color(Color(theme.accent).opacity(0.55)))
                } else {
                    let shade = min(1.0, 0.45 + Double(p.z) * 0.12)
                    ctx.fill(path, with: .color(.white.opacity(shade)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
