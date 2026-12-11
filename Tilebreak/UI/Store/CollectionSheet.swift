//
//  CollectionSheet.swift
//  Tilebreak
//
//  The one place Tilebreak asks for money: what the Collection adds, one
//  price, restore, and the honest note that it is optional.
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
                    Text("Tilebreak Collection")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("CollectionTitle")
                    VStack(alignment: .leading, spacing: 14) {
                        row("paintpalette", "Three more themes", "Cherry, Lantern and Cyber, each with its own music.")
                        row("square.grid.3x3", "Two more tile face sets", "Garden and Animals. Classic and Icons stay free.")
                        row("checkmark.shield", "Nothing else changes", "Every board, mode, rule and leaderboard is free.")
                    }
                    Text("One purchase, yours on every device signed in to your Apple Account. No subscription.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("The Collection is completely optional. Tilebreak is one of more than 24 apps maintained by one person in his spare time, and they don't earn enough to live on. Your support funds new features and the fixes each new device and software update requires. If you find Tilebreak useful, it is appreciated, and the free app stays free either way.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("CollectionSupportNote")
                    if store.isUnlocked {
                        Label("Tilebreak Collection is unlocked", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                            .accessibilityIdentifier("CollectionUnlocked")
                    } else {
                        Button {
                            Task { await store.buy() }
                        } label: {
                            Text(buyTitle).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(store.isWorking || store.product == nil)
                        .accessibilityIdentifier("CollectionBuyButton")
                        Button("Restore Purchase") { Task { await store.restore() } }
                            .frame(maxWidth: .infinity)
                            .disabled(store.isWorking)
                            .accessibilityIdentifier("CollectionRestoreButton")
                    }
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

    private var buyTitle: String {
        if let price = store.product?.displayPrice {
            return String(localized: "Unlock the Collection for \(price)")
        }
        return String(localized: "Unlock the Collection")
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: 34).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
