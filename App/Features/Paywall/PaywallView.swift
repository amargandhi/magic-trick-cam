//  PaywallView.swift
//  The local SwiftUI paywall: the kit's CompactDuoPaywall (App/Kit/PaywallVariants.swift), fed by
//  PurchaseService. Plans come from Adapty or StoreKit, never from literals. This view owns the states
//  around the offer (loading, failed, success) and the purchase and restore calls.
//
//  App Store guideline 3.1.2 and the closed-display layout are handled by the kit component:
//  - the selected plan's charge sentence ("7 days free, then £29.99 per year…") sits directly above the
//    CTA in a sticky footer, so price and button are above the fold on the 678 pt closed display
//  - two plans side by side; stacked at accessibility sizes, where the footer pins the billed price and
//    the CTA and the scroll leads with the plans
//  - the close button sits in the content column at top trailing, clear of the camera-band rail
//  - Restore purchases, Terms and Privacy under the CTA (at the end of the scroll at accessibility sizes)
//
//  Replace `content` with the product's own words: the headline should name what the person gets.

import StoreKit
import SwiftUI

struct PaywallView: View {
    let placement: Placement

    @Environment(PurchaseService.self) private var purchases
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: Plan.ID = ProductID.annual
    @State private var notice: String?
    @State private var failures = 0
    @State private var showsManageSubscriptions = false

    var body: some View {
        Group {
            if purchases.isPro {
                success
            } else {
                switch purchases.paywallState {
                case .idle, .loading:
                    // Same layout with placeholder plans, so nothing jumps when the real ones arrive.
                    offer(plans: placeholderPlans, onPurchase: { _ in })
                        .redacted(reason: .placeholder)
                case .ready:
                    offer(plans: plans, onPurchase: buy)
                case let .failed(message):
                    failed(message)
                }
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { debugOverlay }
        .task { await load() }
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: purchases.isPro)
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: purchases.paywallState)
        .sensoryFeedback(Tokens.Haptic.success, trigger: purchases.isPro) { _, isPro in isPro }
        .sensoryFeedback(Tokens.Haptic.error, trigger: failures)
        .manageSubscriptionsSheet(isPresented: $showsManageSubscriptions)
    }

    // MARK: Copy

    /// Placeholder copy for the starter. Name what Pro gives in the person's own terms.
    private var content: PaywallContent {
        PaywallContent(
            title: "Every item, on every iPhone",
            subtitle: "Pro opens the locked items and keeps them on each device you use.",
            benefits: [
                .init(systemImage: "lock.open", title: "Locked items open",
                      detail: "The Pro sample item, and any you add later."),
                .init(systemImage: "rectangle.split.2x1", title: "Made for the fold",
                      detail: "Two panes open, one column closed."),
                .init(systemImage: "arrow.clockwise", title: "Yours on every device",
                      detail: "Restore on any iPhone with your Apple Account."),
            ],
            termsURL: AppLinks.terms,
            privacyURL: AppLinks.privacy)
    }

    // MARK: States

    private func offer(plans: [Plan], onPurchase: @escaping (Plan) -> Void) -> some View {
        CompactDuoPaywall(content: content, plans: plans, selection: $selection,
                          isPurchasing: purchases.isPurchasing, notice: notice,
                          onPurchase: onPurchase, onRestore: restore,
                          onClose: { dismiss() }, onMaybeLater: { dismiss() })
    }

    private func failed(_ message: String) -> some View {
        EmptyState(systemImage: "wifi.exclamationmark", title: "Plans didn’t load", message: message,
                   actionTitle: "Try again") {
            Task { await load() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            PaywallCloseButton { dismiss() }
                .padding(.horizontal, Tokens.Space.md)
        }
    }

    private var success: some View {
        ViewThatFits(in: .vertical) {
            successContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView { successContent }
        }
    }

    private var successContent: some View {
        VStack(spacing: Tokens.Space.md) {
            Bead(.check, color: Tokens.Palette.positive, size: Layout.heroGlyph)
            Text("Pro is active")
                .font(Tokens.Typo.display)
                .foregroundStyle(Tokens.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Everything is unlocked. You can manage or cancel your subscription at any time.")
                .font(Tokens.Typo.prose)
                .foregroundStyle(Tokens.Palette.ink2)
                .multilineTextAlignment(.center)
            PrimaryButton("Done") { dismiss() }
                .padding(.top, Tokens.Space.sm)
            Button("Manage subscription") { showsManageSubscriptions = true }
                .font(Tokens.Typo.caption)
                .tint(Tokens.Palette.ink2)
                .frame(minHeight: Tokens.Space.touch)
        }
        .frame(maxWidth: Layout.paywallColumn)
        .padding(Tokens.Space.lg)
        .frame(maxWidth: .infinity)
        .renderSignal(.success)
    }

    /// Debug builds with `-debugOverlay` only: where the plans came from. Never in a demo take or a
    /// screenshot for judging.
    @ViewBuilder private var debugOverlay: some View {
        if LaunchOptions.showsDebugOverlay, let origin = purchases.plans.first?.origin {
            Text(origin == .preview
                 ? "Debug · \(origin.rawValue) · test purchases are off; run from Xcode to buy"
                 : "Debug · \(origin.rawValue) · \(placement.rawValue)")
                .font(Tokens.Typo.caption)
                .foregroundStyle(Tokens.Palette.ink3)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Tokens.Space.md)
        }
    }

    // MARK: Plans and actions

    private var plans: [Plan] {
        purchases.plans.map(Plan.init)
    }

    /// Same shape as real plans, shown redacted while loading.
    private let placeholderPlans = [
        Plan(id: "placeholder.annual", name: "Annual", price: "£00.00", period: "year",
             equivalent: "£0.00 per month", badge: "Save 00%", trialDays: 7),
        Plan(id: "placeholder.monthly", name: "Monthly", price: "£0.00", period: "month", trialDays: 7),
    ]

    private func load() async {
        await purchases.loadPaywall(placement)
        if !purchases.plans.contains(where: { $0.id == selection }), let first = purchases.plans.first {
            selection = first.id
        }
        RenderSignal.mark(.paywall)
    }

    private func buy(_ plan: Plan) {
        guard let storePlan = purchases.plans.first(where: { $0.id == plan.id }) else { return }
        notice = nil
        Task {
            switch await purchases.purchase(storePlan) {
            case .purchased:
                if !purchases.isPro { notice = "Purchase complete. Pro will unlock in a moment." }
            case .pending:
                notice = "Waiting for approval. Pro unlocks as soon as it’s approved."
            case .cancelled:
                break
            case let .failed(message):
                notice = message
                failures += 1
            }
        }
    }

    private func restore() {
        notice = nil
        Task {
            switch await purchases.restore() {
            case .restored:
                break
            case .nothingToRestore:
                notice = "No purchases to restore for this Apple Account."
            case let .failed(message):
                notice = message
                failures += 1
            }
        }
    }
}

private extension Plan {
    init(_ plan: StorePlan) {
        self.init(id: plan.id, name: plan.name, price: plan.price, period: plan.period,
                  equivalent: plan.equivalent, badge: plan.badge, trialDays: plan.trialDays)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        PaywallView(placement: .paywallSettings)
    }
    .environment(PurchaseService(adaptyKey: nil))
    .appRoot()
}
