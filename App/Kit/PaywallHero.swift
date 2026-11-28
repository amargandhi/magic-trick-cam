//  PaywallHero.swift
//  A complete, honest paywall: benefits, plan picker, trial timeline, CTA,
//  restore and legal links. Adapts across the fold via PostureAdaptiveContainer; on a short
//  single column (the closed iPhone Duo) it is CompactDuoPaywall with the same inputs.
//
//  App Store review notes built in (guidelines 3.1.1, 3.1.2):
//   - the billed amount and period are the most prominent price and are repeated in the charge
//     sentence directly above the CTA
//   - trial length, the price after it, auto-renewal and how to cancel are stated in text
//   - Restore purchases, Terms of Use and Privacy Policy are always present (at accessibility text
//     sizes they move from the footer to the end of the scroll, so the price and CTA stay pinned)
//   - a clearly visible close button; no fake urgency, no pre-ticked upsells

import SwiftUI

public struct PaywallContent: Sendable {
    public struct Benefit: Identifiable, Hashable, Sendable {
        public var id: String { title }
        public var systemImage: String
        public var title: String
        public var detail: String

        public init(systemImage: String, title: String, detail: String) {
            self.systemImage = systemImage
            self.title = title
            self.detail = detail
        }
    }

    /// Optional small label above the title, in sentence case ("Sip Pro"). `nil` shows nothing.
    public var eyebrow: String?
    public var title: String
    public var subtitle: String
    public var benefits: [Benefit]
    public var termsURL: URL
    public var privacyURL: URL

    public init(eyebrow: String? = nil, title: String, subtitle: String, benefits: [Benefit], termsURL: URL, privacyURL: URL) {
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
        self.benefits = benefits
        self.termsURL = termsURL
        self.privacyURL = privacyURL
    }

    /// Placeholder copy for previews and the gallery.
    public static let sample = PaywallContent(
        title: "Keep every good day going",
        subtitle: "Your plan is ready. Try all of it free for a week, then decide.",
        benefits: [
            Benefit(systemImage: "sparkles", title: "A plan shaped by your answers", detail: "Rebuilt each morning from what you did yesterday."),
            Benefit(systemImage: "chart.line.uptrend.xyaxis", title: "Progress you can read", detail: "Weekly summaries in plain words, with the numbers behind them."),
            Benefit(systemImage: "bell.badge", title: "Gentle reminders", detail: "Timed for you. Easy to pause."),
        ],
        // Apple's standard EULA; replace both with your own pages.
        termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!,
        privacyURL: URL(string: "https://example.com/privacy")!
    )
}

public struct PaywallHero: View {
    private let content: PaywallContent
    private let plans: [Plan]
    @Binding private var selection: Plan.ID
    private let isPurchasing: Bool
    private let notice: String?
    private let layout: PostureLayout?
    private let onPurchase: (Plan) -> Void
    private let onRestore: () -> Void
    private let onClose: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// - Parameters:
    ///   - isPurchasing: shows the loading CTA and blocks repeat taps.
    ///   - notice: a plain sentence for a failure or "Nothing to restore".
    ///   - layout: force a posture layout (demos). `nil` adapts automatically.
    ///   - onClose: pass a handler to show the close button. Always pass one in a real flow.
    public init(content: PaywallContent,
                plans: [Plan],
                selection: Binding<Plan.ID>,
                isPurchasing: Bool = false,
                notice: String? = nil,
                layout: PostureLayout? = nil,
                onPurchase: @escaping (Plan) -> Void,
                onRestore: @escaping () -> Void,
                onClose: (() -> Void)? = nil) {
        self.content = content
        self.plans = plans
        self._selection = selection
        self.isPurchasing = isPurchasing
        self.notice = notice
        self.layout = layout
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onClose = onClose
    }

    private var selected: Plan? { plans.first { $0.id == selection } ?? plans.first }

    public var body: some View {
        // A short single column (the closed iPhone Duo, 678 pt) cannot fit this hero, the plans and the
        // sticky footer: the plan cards were cut by the footer. There it is `CompactDuoPaywall` with the
        // same inputs, so the price and the CTA stay above the fold. A forced layout is honoured as is.
        GeometryReader { proxy in
            if layout == nil || layout == .compact,
               PostureRules().isShort(proxy.size, horizontalSizeClass: horizontalSizeClass) {
                CompactDuoPaywall(content: content, plans: plans, selection: $selection,
                                  isPurchasing: isPurchasing, notice: notice,
                                  onPurchase: onPurchase, onRestore: onRestore, optionalClose: onClose)
            } else {
                tall
            }
        }
    }

    private var tall: some View {
        PostureAdaptiveContainer(layout: layout) {
            hero
        } secondary: {
            VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                PlanPicker(plans: plans, selection: $selection)
                if let plan = selected, let days = plan.trialDays {
                    VStack(alignment: .leading, spacing: Tokens.Space.md) {
                        Text("How the trial works").kitEyebrow()
                        // No reminder step: the kit schedules no notifications.
                        TrialTimeline(trialDays: days, price: plan.price, period: plan.period)
                    }
                    .transition(.opacity)
                }
                if typeSize.isAccessibilitySize {
                    // Moved out of the pinned footer so the price and CTA fit on the first screen.
                    PaywallTerms(content: content, isPurchasing: isPurchasing, onRestore: onRestore, onMaybeLater: nil)
                }
            }
            .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: selection)
        } footer: {
            // Charge sentence directly above the CTA, then Restore, Terms and Privacy. At accessibility
            // sizes, only the charge line with the billed amount and the CTA.
            PaywallOffer(content: content, plan: selected, isPurchasing: isPurchasing, notice: notice,
                         style: typeSize.isAccessibilitySize ? .pinned : .standard,
                         onPurchase: onPurchase, onRestore: onRestore, onMaybeLater: nil)
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.lg) {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                if let eyebrow = content.eyebrow {
                    Text(eyebrow).kitEyebrow()
                }
                Text(content.title)
                    .font(Tokens.Typo.display)
                    .foregroundStyle(Tokens.Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                if !content.subtitle.isEmpty {
                    Text(content.subtitle)
                        .font(Tokens.Typo.prose)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
            }
            // Leave room for the close button.
            .padding(.trailing, onClose == nil ? 0 : Tokens.Space.xl)

            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(content.benefits.enumerated()), id: \.element.id) { index, benefit in
                    if index > 0 { Hairline() }
                    HStack(alignment: .top, spacing: Tokens.Space.sm) {
                        Image(systemName: benefit.systemImage)
                            .font(Tokens.Typo.headline)
                            // ink2, not the accent: the accent is for the CTA and the selected plan only.
                            .foregroundStyle(Tokens.Palette.ink2)
                            .frame(width: Tokens.Space.lg)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                            Text(benefit.title).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
                            Text(benefit.detail).font(Tokens.Typo.subhead).foregroundStyle(Tokens.Palette.ink2)
                        }
                    }
                    .padding(.vertical, Tokens.Space.sm)
                    .accessibilityElement(children: .combine)
                    .kitStagger(index: index)
                }
            }
        }
    }

    @ViewBuilder private var closeButton: some View {
        if let onClose {
            // Same inset as the close bar of the other kit paywalls, so the button never moves between them.
            PaywallCloseButton(action: onClose)
                .padding(.trailing, Tokens.Space.md)
                .padding(.top, Tokens.Space.xxs)
        }
    }
}

#Preview("PaywallHero") {
    @Previewable @State var selection = Plan.samples[0].id
    @Previewable @State var purchasing = false
    PaywallHero(content: .sample, plans: Plan.samples, selection: $selection, isPurchasing: purchasing,
                onPurchase: { _ in purchasing.toggle() }, onRestore: {}, onClose: {})
        .kitRoot()
}
