//
//  CollectionSheet.swift
//  Tilebreak
//
//  The one place Tilebreak asks for money: themed layout packs ($1.99 each),
//  the Complete Collection, one free pack of your choice, restore, and the
//  honest note that it is all optional. Not reachable from the UI until the
//  first pack ships (CollectionStore.shippedPacks is empty), so a build never
//  shows a store with nothing in it.
//

import SwiftUI
import StoreKit

struct CollectionSheet: View {
    @Binding var isPresented: Bool
    private let store = CollectionStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Layout Packs")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("CollectionTitle")
                    Text("Themed board shapes. Everything already in Tilebreak stays included.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Each pack also adds a matching table theme and music.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("CollectionThemeNote")
                    if store.freeClaim == nil {
                        Text("Choose your free pack: pick any one below and it is yours.")
                            .font(.headline)
                            .accessibilityIdentifier("CollectionFreeClaimHint")
                    }
                    ForEach(store.shippedPacks, id: \.self) { slug in
                        packRow(slug)
                    }
                    if store.ownsCompleteCollection {
                        Label("Complete Collection is unlocked", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                            .accessibilityIdentifier("CollectionUnlocked")
                    } else {
                        Button {
                            Task { await store.buyCompleteCollection() }
                        } label: {
                            Text(collectionTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(store.isWorking || collectionProduct == nil)
                        .accessibilityIdentifier("CollectionBuyButton")
                    }
                    Button("Restore Purchase") { Task { await store.restore() } }
                        .frame(maxWidth: .infinity)
                        .disabled(store.isWorking)
                        .accessibilityIdentifier("CollectionRestoreButton")
                    Text("One-time purchases, yours on every device signed in to your Apple Account. No subscription is needed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Layout packs are completely optional. Tilebreak is one of more than 24 apps maintained by one person in his spare time, and they don't earn enough to live on. Your support funds new features and the fixes each new device and software update requires. Every mode, rule and leaderboard works without them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("CollectionSupportNote")
                    if let message = store.message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isPresented = false }.accessibilityIdentifier("CollectionDoneButton")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .task { await store.refresh() }
    }

    private var collectionProduct: Product? { store.products[CollectionAccess.collectionProductID] }

    private var collectionTitle: String {
        if let price = collectionProduct?.displayPrice {
            return String(localized: "Complete Collection for \(price)")
        }
        return String(localized: "Complete Collection")
    }

    @ViewBuilder
    private func packRow(_ slug: String) -> some View {
        let product = store.products[CollectionAccess.productID(forPack: slug)]
        let pack = PackCatalog.shared.pack(slug: slug)
        VStack(alignment: .leading, spacing: 8) {
        HStack {
            Text(pack?.name ?? slug.capitalized).font(.headline)
            Spacer()
            if store.isUnlocked(pack: slug) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else if store.freeClaim == nil {
                Button("Free") { store.claimFreePack(slug) }.buttonStyle(.bordered)
            } else {
                Button(product?.displayPrice ?? "") { Task { await store.buy(pack: slug) } }
                    .buttonStyle(.bordered)
                    .disabled(store.isWorking || product == nil)
            }
        }
        if let pack {
            // Preview before buying: every shape in the pack, locked or not.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(pack.layouts, id: \.id) { def in
                        VStack(spacing: 4) {
                            LayoutThumbnail(positions: def.positions)
                                .frame(width: 64, height: 88)
                            Text(def.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        }
        .accessibilityIdentifier("CollectionPack.\(slug)")
    }
}

/// A flat silhouette of a layout (base layer shaded, upper layers lighter),
/// used to preview a pack's shapes before buying.
struct LayoutThumbnail: View {
    let positions: [Position]

    var body: some View {
        Canvas { ctx, size in
            guard let maxX = positions.map(\.x).max(), let maxY = positions.map(\.y).max() else { return }
            let cols = CGFloat(maxX + 2), rows = CGFloat(maxY + 2)
            let unit = min(size.width / cols, size.height / rows)
            let ox = (size.width - cols * unit) / 2, oy = (size.height - rows * unit) / 2
            for p in positions.sorted(by: { $0.z < $1.z }) {
                let inset = unit * 0.1
                let rect = CGRect(x: ox + CGFloat(p.x) * unit + inset - CGFloat(p.z) * unit * 0.12,
                                  y: oy + CGFloat(p.y) * unit + inset - CGFloat(p.z) * unit * 0.12,
                                  width: unit * 2 - inset * 2, height: unit * 2 - inset * 2)
                let shade = min(1.0, 0.45 + Double(p.z) * 0.12)
                ctx.fill(Path(roundedRect: rect, cornerRadius: unit * 0.3), with: .color(.white.opacity(shade)))
            }
        }
        .accessibilityHidden(true)
    }
}
