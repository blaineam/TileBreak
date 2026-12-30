//
//  SuitePlansSheet.swift
//  Tilebreak
//
//  Player Won, Ultimate and Ultimate Lifetime. Loading, trial eligibility,
//  purchase and restore are MillerSuite's `SuitePaywallModel`; the view is
//  Tilebreak's own so every line is localized. Prices come only from StoreKit.
//  Reached from the pack store, never during play.
//

import MillerSuite
import SwiftUI

struct SuitePlansSheet: View {
    private let store: CollectionStore
    @State private var model: SuitePaywallModel
    @Environment(\.dismiss) private var dismiss

    private static let accent = Color(red: 0.36, green: 0.82, blue: 0.86)

    init(store: CollectionStore = .shared) {
        self.store = store
        _model = State(initialValue: SuitePaywallModel(bundleID: PlayerWonEntitlement.bundleID, family: .game))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.bold))
                        .padding(10)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Done")
                .accessibilityIdentifier("SuiteDoneButton")
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    ForEach(model.plans) { card($0) }
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(.white.opacity(0.75))
                    }
                    notes
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            bottomBar
        }
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(red: 0.06, green: 0.09, blue: 0.15), Color(red: 0.03, green: 0.05, blue: 0.09)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .tint(Self.accent)
        .preferredColorScheme(.dark)
        .task {
            model.onPurchased = { [store] in await store.refresh() }
            await model.load()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Player Won")
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("SuiteTitle")
            Text("Every layout pack, including new ones, in Tilebreak and the other Player Won games while you are subscribed. Ultimate adds every app too. Packs you buy outright are always yours.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
            if store.bundleActive {
                Label("Your plan is active: every pack is unlocked", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Self.accent)
                    .accessibilityIdentifier("SuiteActive")
            }
        }
    }

    private func card(_ plan: SuitePaywallModel.Plan) -> some View {
        let selected = model.selected == plan.id
        return Button {
            model.selected = plan.id
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.title(for: plan)).font(.headline)
                    Text(subtitle(plan)).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 8)
                Text(plan.displayPrice).font(.system(.title3, design: .rounded, weight: .bold))
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Self.accent : .white.opacity(0.5))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Self.accent : .white.opacity(0.14), lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("SuitePlan.\(plan.id)")
    }

    private static func title(for plan: SuitePaywallModel.Plan) -> String {
        let ultimate = plan.tier == .ultimate
        switch plan.kind {
        case .monthly:
            return ultimate ? String(localized: "Ultimate Monthly") : String(localized: "Player Won Monthly")
        case .yearly:
            return ultimate ? String(localized: "Ultimate Yearly") : String(localized: "Player Won Yearly")
        case .lifetime:
            return String(localized: "Ultimate Lifetime")
        }
    }

    private func subtitle(_ plan: SuitePaywallModel.Plan) -> String {
        switch plan.kind {
        case .monthly: return String(localized: "Billed monthly")
        case .yearly:
            if let days = plan.trialDays { return String(localized: "\(days)-day free trial, then yearly") }
            return String(localized: "Billed yearly")
        case .lifetime: return String(localized: "One payment. Every app and game, for good.")
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the free app stays free either way.")
                .accessibilityIdentifier("SuiteSupportNote")
            if model.selectedPlan?.kind == .lifetime {
                Text("One payment, no subscription and nothing to cancel. It unlocks every app and game in the Miller Suite and Player Won, including ones added later. Gifts arrive as an offer code you can redeem here.")
            } else {
                Text("A subscription. Cancel any time in your Apple Account settings; a one-time unlock inside each app remains available.")
            }
        }
        .font(.footnote)
        .foregroundStyle(.white.opacity(0.7))
        .padding(.top, 6)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Button {
                Task { await model.buySelected() }
            } label: {
                Text(buyTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Self.accent, in: Capsule())
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            .disabled(model.busy || model.selectedPlan == nil)
            .accessibilityIdentifier("SuiteBuyButton")
            if let renewalLine {
                Text(renewalLine)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("SuiteRenewalLine")
            }
            HStack(spacing: 24) {
                Button("Restore Purchase") { Task { await model.restore() } }
                    .disabled(model.busy)
                    .accessibilityIdentifier("SuiteRestoreButton")
                if SuiteOfferCode.isSupported {
                    Button("Redeem offer code") { Task { await SuiteOfferCode.present() } }
                        .accessibilityIdentifier("SuiteRedeemOfferCode")
                }
            }
            .font(.subheadline.weight(.semibold))
            HStack(spacing: 18) {
                Link("Terms of Use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    .accessibilityIdentifier("SuiteTermsLink")
                Link("Privacy Policy", destination: URL(string: "https://wemiller.com/privacy/")!)
                    .accessibilityIdentifier("SuitePrivacyLink")
            }
            .font(.footnote)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var buyTitle: String {
        guard let plan = model.selectedPlan else { return String(localized: "Subscribe") }
        if plan.kind == .lifetime { return String(localized: "Buy for \(plan.displayPrice)") }
        if let days = plan.trialDays { return String(localized: "Try \(days) days free") }
        return String(localized: "Subscribe")
    }

    /// Trial, price, renewal and where to cancel, localized by the package.
    private var renewalLine: String? {
        guard let plan = model.selectedPlan, plan.kind != .lifetime else { return nil }
        return SuiteCopy.renewalLine(period: plan.kind == .yearly ? .year : .month,
                                     trialDays: plan.trialDays, price: plan.displayPrice)
    }

    /// The package reports in English; say it in the player's language.
    private var message: String? {
        guard let report = model.message else { return nil }
        switch report {
        case "Purchases restored.": return String(localized: "Purchases restored.")
        case "The purchase is waiting for approval.": return String(localized: "The purchase is waiting for approval.")
        case "Could not reach the App Store. Try again later.", "Purchases are not available right now.":
            return String(localized: "Purchases are not available right now.")
        default: return String(localized: "The purchase did not complete.")
        }
    }
}
