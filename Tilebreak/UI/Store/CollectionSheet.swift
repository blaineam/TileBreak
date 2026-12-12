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
                    Text("Themed layouts, each with its own music and background. Everything already in Tilebreak stays included.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
        HStack {
            Text(slug.capitalized).font(.headline)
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
        .accessibilityIdentifier("CollectionPack.\(slug)")
    }
}
