//  PaywallVariants.swift
//  A single offer after a result, and a short-screen paywall with a pinned offer.
//  Also the pieces every kit paywall shares: the close button and the purchase footer
//  (charge sentence directly above the CTA, then one secondary row).

import SwiftUI

/// Shows a completed result above a single subscription offer.
public struct ReceiptPaywall<Preview: View>: View {
    private let preview: Preview
    private let content: PaywallContent
    private let plan: Plan
    private let isPurchasing: Bool
    private let notice: String?
    private let onPurchase: (Plan) -> Void
    private let onRestore: () -> Void
    private let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(content: PaywallContent,
                plan: Plan,
                isPurchasing: Bool = false,
                notice: String? = nil,
                onPurchase: @escaping (Plan) -> Void,
                onRestore: @escaping () -> Void,
                onClose: @escaping () -> Void,
                @ViewBuilder preview: () -> Preview) {
        self.content = content
        self.plan = plan
        self.isPurchasing = isPurchasing
        self.notice = notice
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onClose = onClose
        self.preview = preview()
    }

    public var body: some View {
        VStack(spacing: 0) {
            PaywallCloseBar(eyebrow: content.eyebrow, onClose: onClose)
            if typeSize.isAccessibilitySize {
                // The result alone can fill a short screen at these sizes, so the billed price and the
                // CTA are pinned under the scroll; the trial, renewal terms and links follow the result.
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                        preview
                        PaywallIntro(content: content)
                        PaywallTrial(plan: plan)
                        PaywallTerms(content: content, isPurchasing: isPurchasing,
                                     onRestore: onRestore, onMaybeLater: nil)
                    }
                    .modifier(PaywallColumn())
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity, alignment: .top)

                PaywallFooterBar(content: content, plan: plan, isPurchasing: isPurchasing, notice: notice,
                                 style: .pinned, onPurchase: onPurchase, onRestore: onRestore, onMaybeLater: nil)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                        preview
                        PaywallIntro(content: content)
                        // No plan cards here, so the offer shows the billed amount as the largest price.
                        PaywallOffer(content: content, plan: plan, isPurchasing: isPurchasing, notice: notice,
                                     style: .billedAmount, onPurchase: onPurchase, onRestore: onRestore, onMaybeLater: nil)
                        PaywallTrial(plan: plan)
                    }
                    .modifier(PaywallColumn())
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }
}

/// A paywall for short screens (the closed iPhone Duo is 678 pt tall), with a sticky purchase footer.
///
/// Default text sizes: the footer pins the charge sentence for the selected plan ("7 days free, then
/// £29.99 per year…"), the CTA directly under it, and one secondary row ("Maybe later", Restore, Terms,
/// Privacy). Both plans sit side by side above it. Benefits sit above the plans only when the headline,
/// the benefits and the plans all fit above the footer; otherwise the plans move up under the headline
/// and the benefits follow them. Whatever follows the plans (benefits, then the trial timeline) shows
/// in whole rows only: what does not fit above the footer waits behind one "And 2 more" row, so the
/// fold never cuts a row in half. `showsBenefits: false` drops the benefits; an empty `subtitle` is skipped.
///
/// Accessibility text sizes: the footer pins only the charge line, with the selected plan's billed
/// price, and the wrapping CTA. The scroll leads with the offer (plans stacked, then the trial), then
/// the headline and benefits, then the renewal terms and the secondary row.
public struct CompactDuoPaywall: View {
    private let content: PaywallContent
    private let plans: [Plan]
    @Binding private var selection: Plan.ID
    private let isPurchasing: Bool
    private let notice: String?
    private let showsBenefits: Bool
    private let onPurchase: (Plan) -> Void
    private let onRestore: () -> Void
    private let onClose: (() -> Void)?
    private let onMaybeLater: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - showsBenefits: `false` never shows `content.benefits`.
    ///   - onClose: the close button. Always shown.
    ///   - onMaybeLater: pass a handler to add "Maybe later" to the secondary row under the CTA.
    public init(content: PaywallContent,
                plans: [Plan],
                selection: Binding<Plan.ID>,
                isPurchasing: Bool = false,
                notice: String? = nil,
                showsBenefits: Bool = true,
                onPurchase: @escaping (Plan) -> Void,
                onRestore: @escaping () -> Void,
                onClose: @escaping () -> Void,
                onMaybeLater: (() -> Void)? = nil) {
        self.content = content
        self.plans = plans
        self._selection = selection
        self.isPurchasing = isPurchasing
        self.notice = notice
        self.showsBenefits = showsBenefits
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onClose = onClose
        self.onMaybeLater = onMaybeLater
    }

    /// For `PaywallHero` on a short screen, whose close button is optional.
    init(content: PaywallContent, plans: [Plan], selection: Binding<Plan.ID>, isPurchasing: Bool,
         notice: String?, onPurchase: @escaping (Plan) -> Void, onRestore: @escaping () -> Void,
         optionalClose: (() -> Void)?) {
        self.content = content
        self.plans = plans
        self._selection = selection
        self.isPurchasing = isPurchasing
        self.notice = notice
        self.showsBenefits = true
        self.onPurchase = onPurchase
        self.onRestore = onRestore
        self.onClose = optionalClose
        self.onMaybeLater = nil
    }

    private var selected: Plan? {
        plans.first { $0.id == selection } ?? plans.first
    }

    /// The selection, falling back to the first plan when the bound id is not among `plans`.
    private var pickerSelection: Binding<Plan.ID> {
        Binding(get: { self.selected?.id ?? selection }, set: { selection = $0 })
    }

    private var hasBenefits: Bool { showsBenefits && !content.benefits.isEmpty }

    public var body: some View {
        VStack(spacing: 0) {
            PaywallCloseBar(eyebrow: content.eyebrow, onClose: onClose)
            if typeSize.isAccessibilitySize {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.lg) {
                        picker
                        if let selected {
                            PaywallTrial(plan: selected)
                        }
                        PaywallIntro(content: content)
                        benefits
                        PaywallTerms(content: content, isPurchasing: isPurchasing,
                                     onRestore: onRestore, onMaybeLater: onMaybeLater)
                    }
                    .modifier(PaywallColumn())
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity, alignment: .top)

                footer(.pinned)
            } else {
                Group {
                    if hasBenefits {
                        // ViewThatFits takes the first option whose ideal height fits the space above the
                        // footer. The first is measured by a hidden copy of headline + benefits + plans,
                        // and draws the real, scrollable content over it.
                        ViewThatFits(in: .vertical) {
                            aboveTheFold
                                .hidden()
                                .accessibilityHidden(true)
                                .frame(maxHeight: .infinity, alignment: .top)
                                .overlay(alignment: .top) { scroller(benefitsFirst: true) }
                            scroller(benefitsFirst: false)
                        }
                    } else {
                        scroller(benefitsFirst: false)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)

                footer(.standard)
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
    }

    private func footer(_ style: PaywallOffer.Style) -> some View {
        PaywallFooterBar(content: content, plan: selected, isPurchasing: isPurchasing, notice: notice,
                         style: style, onPurchase: onPurchase, onRestore: onRestore, onMaybeLater: onMaybeLater)
    }

    private func scroller(benefitsFirst: Bool) -> some View {
        CompactPaywallScroll(content: content, benefits: hasBenefits ? content.benefits : [],
                             benefitsFirst: benefitsFirst, plans: plans, selection: pickerSelection,
                             trialPlan: selected)
    }

    /// Side by side at default sizes; stacked rows at accessibility sizes (PlanPicker decides).
    @ViewBuilder private var picker: some View {
        if selected != nil {
            PlanPicker(plans: plans, selection: pickerSelection, axis: .horizontal)
        }
    }

    /// What must fit above the footer for benefits to go first. Same layout as `hero(benefitsFirst: true)`
    /// down to the plans. The constant selection keeps this copy's selection haptic silent.
    private var aboveTheFold: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            PaywallIntro(content: content)
            benefits
            if let first = plans.first {
                PlanPicker(plans: plans, selection: .constant(first.id), axis: .horizontal)
            }
        }
        .modifier(PaywallColumn())
    }

    @ViewBuilder private var benefits: some View {
        if hasBenefits {
            PaywallBenefits(benefits: content.benefits)
        }
    }
}

/// The scrolling part of `CompactDuoPaywall` at default text sizes: the headline, the plans, and what
/// follows them (benefits, then the trial timeline).
///
/// The items after the plans show only as far as they fit above the footer, in whole rows: full rows
/// when at least one fits, otherwise benefit titles alone. The rest waits behind one quiet row ("And 2
/// more", or "See what’s included" when no benefit fits) that reveals everything in place. Hidden
/// full-height copies measure where each row ends, so the visible layout never feeds back into the
/// measurement.
private struct CompactPaywallScroll: View {
    let content: PaywallContent
    /// Already empty when benefits are off.
    let benefits: [PaywallContent.Benefit]
    /// All benefits sit above the plans (they fit); only the trial follows the plans.
    let benefitsFirst: Bool
    let plans: [Plan]
    @Binding var selection: Plan.ID
    let trialPlan: Plan?

    @State private var viewport: CGFloat = 0
    /// Bottom edges in the column: -1 the plans, `i` tail item `i` in full, `titleKey + i` benefit `i`'s
    /// title alone.
    @State private var bottoms: [Int: CGFloat] = [:]
    @State private var moreHeight: CGFloat = 0
    @State private var showsAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "CompactPaywallScroll"
    private static let titleKey = 1_000

    private var tailBenefits: [PaywallContent.Benefit] { benefitsFirst ? [] : benefits }
    private var hasTrial: Bool { trialPlan?.trialDays != nil }
    /// Benefit rows after the plans, then the trial: the items that may wait behind the "more" row.
    private var tailCount: Int { tailBenefits.count + (hasTrial ? 1 : 0) }

    /// How many tail items show, and whether benefits show as titles only. Everything until measured,
    /// and everything after the "more" row is tapped.
    private var fit: (count: Int, titlesOnly: Bool) {
        let count = tailCount
        let measured = viewport > 0 && moreHeight > 0 && (-1..<count).allSatisfy { bottoms[$0] != nil }
            && tailBenefits.indices.allSatisfy { bottoms[Self.titleKey + $0] != nil }
        guard !showsAll, count > 0, measured else { return (count, false) }
        // The column pads the content by `Space.md` at the top and the bottom.
        let limit = viewport - 2 * Tokens.Space.md
        if let last = bottoms[count - 1], last <= limit { return (count, false) }
        // The "more" row follows the last shown row at the benefit spacing.
        func fits(_ key: Int) -> Bool {
            guard let bottom = bottoms[key] else { return false }
            return bottom + Tokens.Space.sm + moreHeight <= limit
        }
        var full = 0
        while full < count, fits(full) { full += 1 }
        if full > 0 { return (full, false) }
        var titles = 0
        while titles < tailBenefits.count, fits(Self.titleKey + titles) { titles += 1 }
        return (titles, titles > 0)
    }

    var body: some View {
        let fit = fit
        ScrollView {
            column(limit: fit.count, titlesOnly: fit.titlesOnly, measuring: false)
                .background(alignment: .top) {
                    ZStack(alignment: .top) {
                        column(limit: tailCount, titlesOnly: false, measuring: true)
                        column(limit: tailBenefits.count, titlesOnly: true, measuring: true)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)
                }
                .coordinateSpace(.named(Self.space))
                .modifier(PaywallColumn())
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: showsAll)
    }

    /// `limit` tail items, then the "more" row when some are left out. A measuring copy reports where
    /// the plans and each tail item end (full rows, or titles alone), and how tall the "more" row is.
    private func column(limit: Int, titlesOnly: Bool, measuring: Bool) -> some View {
        let shownBenefits = min(limit, tailBenefits.count)
        let showsTrial = hasTrial && limit == tailCount && !titlesOnly
        // Something waits behind the "more" row: rows that did not fit, or the details of title-only rows.
        let collapsed = !measuring && (limit < tailCount || titlesOnly)
        let hiddenBenefits = tailBenefits.count - shownBenefits
        let trialHidden = hasTrial && !showsTrial
        return VStack(alignment: .leading, spacing: Tokens.Space.md) {
            PaywallIntro(content: content)
            if benefitsFirst, !benefits.isEmpty {
                PaywallBenefits(benefits: benefits)
            }
            Group {
                if measuring, let first = plans.first {
                    // A constant selection keeps this copy's selection haptic silent.
                    PlanPicker(plans: plans, selection: .constant(first.id), axis: .horizontal)
                } else {
                    PlanPicker(plans: plans, selection: $selection, axis: .horizontal)
                }
            }
            .modifier(BottomReader(key: -1, space: Self.space, isOn: measuring && !titlesOnly, bottoms: $bottoms))
            if shownBenefits > 0 || (measuring && !titlesOnly) {
                VStack(alignment: .leading, spacing: Tokens.Space.sm) {
                    ForEach(Array(tailBenefits.prefix(shownBenefits).enumerated()), id: \.element.id) { index, benefit in
                        PaywallBenefitRow(benefit: benefit, titleOnly: titlesOnly)
                            .kitStagger(index: index)
                            .modifier(BottomReader(key: titlesOnly ? Self.titleKey + index : index, space: Self.space,
                                                   isOn: measuring, bottoms: $bottoms))
                            .transition(.opacity)
                    }
                    if collapsed {
                        moreRow(hiddenBenefits: hiddenBenefits, shown: shownBenefits, trialHidden: trialHidden)
                    }
                    if measuring && !titlesOnly {
                        // Only to measure the "more" row's height.
                        moreRow(hiddenBenefits: 1, shown: 1, trialHidden: false)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { moreHeight = $0 }
                    }
                }
            } else if collapsed {
                // Nothing fits after the plans: the row sits right under them.
                moreRow(hiddenBenefits: hiddenBenefits, shown: 0, trialHidden: trialHidden)
            }
            if let trialPlan, showsTrial {
                PaywallTrial(plan: trialPlan)
                    .modifier(BottomReader(key: tailCount - 1, space: Self.space, isOn: measuring, bottoms: $bottoms))
                    .transition(.opacity)
            }
        }
    }

    /// A quiet text row, aligned with the benefit titles: "And 2 more"; "See what’s included" when no
    /// benefit is shown; "How the trial works" when only the trial is left; "See details" when only the
    /// details of title-only rows are. Its layout height is its text (so it costs little above the
    /// fold); its hit area is at least `Space.touch` tall.
    private func moreRow(hiddenBenefits: Int, shown: Int, trialHidden: Bool) -> some View {
        let title: String
        let spoken: String
        if hiddenBenefits > 0 {
            title = shown == 0 ? "See what’s included" : "And \(hiddenBenefits) more"
            spoken = "Show \(hiddenBenefits) more \(hiddenBenefits == 1 ? "benefit" : "benefits")"
                + (trialHidden ? " and how the trial works" : "")
        } else if trialHidden {
            title = "How the trial works"
            spoken = "Show how the trial works"
        } else {
            title = "See details"
            spoken = "Show the details of each benefit"
        }
        return Button {
            showsAll = true
        } label: {
            HStack(spacing: Tokens.Space.xxs) {
                Text(title)
                Image(systemName: "chevron.down")
                    .font(Tokens.Typo.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(Tokens.Typo.subhead.weight(.medium))
            .foregroundStyle(Tokens.Palette.ink2)
            .contentShape(Rectangle().inset(by: -Tokens.Space.sm))
        }
        .buttonStyle(.plain)
        .padding(.leading, shown > 0 ? Tokens.Space.lg + Tokens.Space.sm : 0)
        .accessibilityLabel(spoken)
        .transition(.opacity)
    }
}

/// Reports a view's bottom edge in a named coordinate space into `bottoms[key]`. Off: a pass-through.
private struct BottomReader: ViewModifier {
    let key: Int
    let space: String
    let isOn: Bool
    @Binding var bottoms: [Int: CGFloat]

    func body(content: Content) -> some View {
        if isOn {
            content.onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(space)).maxY } action: { bottom in
                if bottoms[key] != bottom { bottoms[key] = bottom }
            }
        } else {
            content
        }
    }
}

// MARK: - Shared paywall pieces

/// The close control: an × on a soft circle. The circle is a scaled metric of `Space.xl` relative to
/// the symbol's text style, so symbol and circle grow together. Both stop at the first accessibility
/// size, so the bar never crowds the offer; beyond that, a long press shows the large content viewer.
/// The hit area never drops below `Space.touch`.
struct PaywallCloseButton: View {
    let action: () -> Void

    var body: some View {
        Glyph(action: action)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private struct Glyph: View {
        let action: () -> Void
        @ScaledMetric(relativeTo: .subheadline) private var diameter = Tokens.Space.xl

        var body: some View {
            let hitArea = max(diameter, Tokens.Space.touch)
            Button(action: action) {
                Image(systemName: "xmark")
                    .font(Tokens.Typo.subhead.weight(.semibold))
                    .foregroundStyle(Tokens.Palette.ink2)
                    .frame(width: diameter, height: diameter)
                    .background(Tokens.Palette.soft, in: Circle())
                    .frame(width: hitArea, height: hitArea)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityShowsLargeContentViewer {
                Label("Close", systemImage: "xmark")
            }
        }
    }
}

enum PaywallCopy {
    static let renewal = "Renews automatically. Cancel in Settings at least 24 hours before renewal."

    static func cta(_ plan: Plan) -> String {
        plan.trialDays.map { "Start \($0)-day free trial" } ?? "Subscribe"
    }
}

/// The purchase block every kit paywall ends with. Top to bottom: an optional notice, the charge
/// sentence for the selected plan directly above the CTA, the CTA, then one secondary row
/// ("Maybe later" when given, Restore, Terms, Privacy).
struct PaywallOffer: View {
    enum Style {
        /// Charge sentence with the renewal terms, CTA, secondary row. The plan cards show the billed amount.
        case standard
        /// No plan cards: the charge sentence at body size with the billed amount in `Typo.data`, the
        /// renewal terms under it, then the CTA and the secondary row. One statement of the price, not two.
        case billedAmount
        /// Accessibility sizes, in a sticky footer: the charge line with the billed amount in `Typo.data`,
        /// and the CTA. Put `PaywallTerms` in the scrolling content.
        case pinned
    }

    let content: PaywallContent
    let plan: Plan?
    let isPurchasing: Bool
    let notice: String?
    let style: Style
    let onPurchase: (Plan) -> Void
    let onRestore: () -> Void
    let onMaybeLater: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Tokens.Space.xs) {
            if let notice {
                Label(notice, systemImage: "exclamationmark.circle")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let plan {
                PaywallCharge(plan: plan, emphasis: emphasis)
                PrimaryButton(PaywallCopy.cta(plan), isLoading: isPurchasing) { onPurchase(plan) }
            } else {
                Text("No plans available")
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
            }
            if style != .pinned {
                PaywallLinks(content: content, isPurchasing: isPurchasing, alignment: .center,
                             onRestore: onRestore, onMaybeLater: onMaybeLater)
            }
        }
        .multilineTextAlignment(.center)
        // The price in the charge sentence rolls when the plan changes.
        .animation(Tokens.Motion.resolved(reduceMotion: reduceMotion), value: plan?.id)
    }

    private var emphasis: PaywallCharge.Emphasis {
        switch style {
        case .standard: .standard
        case .billedAmount: .prominent
        case .pinned: .pinned
        }
    }
}

/// "7 days free, then £29.99 per year." built from the plan, then (unless pinned) the renewal terms.
/// The billed amount is in the data voice (tabular figures) and in ink.
struct PaywallCharge: View {
    enum Emphasis {
        /// One caption sentence with the renewal terms; the amount in `Typo.dataSmall`.
        case standard
        /// No plan cards above it: the charge at body size with the amount in `Typo.data`, then the
        /// renewal terms as a caption.
        case prominent
        /// Accessibility sizes: the charge alone, amount in `Typo.data`, the most prominent price.
        case pinned
    }

    let plan: Plan
    let emphasis: Emphasis

    var body: some View {
        Group {
            switch emphasis {
            case .standard:
                Text("\(charge) \(PaywallCopy.renewal)")
                    .font(Tokens.Typo.caption)
            case .prominent:
                VStack(spacing: Tokens.Space.xxs) {
                    charge.font(Tokens.Typo.body)
                    Text(PaywallCopy.renewal).font(Tokens.Typo.caption)
                }
            case .pinned:
                charge.font(Tokens.Typo.caption)
            }
        }
        .foregroundStyle(Tokens.Palette.ink2)
        .contentTransition(.numericText())
        .fixedSize(horizontal: false, vertical: true)
    }

    private var charge: Text {
        let amount = Text(plan.price)
            .font(emphasis == .standard ? Tokens.Typo.dataSmall : Tokens.Typo.data)
            .foregroundStyle(Tokens.Palette.ink)
        // A no-break space keeps "per year." on one line when the amount wraps at large sizes.
        let period = "per\u{00A0}\(plan.period)"
        if let days = plan.trialDays {
            return Text("\(days) days free, then \(amount) \(period).")
        }
        return Text("\(amount) \(period).")
    }
}

/// At accessibility sizes, what leaves the pinned footer for the end of the scroll: the renewal terms
/// and the secondary row, stacked.
struct PaywallTerms: View {
    let content: PaywallContent
    let isPurchasing: Bool
    let onRestore: () -> Void
    let onMaybeLater: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text(PaywallCopy.renewal)
                .font(Tokens.Typo.caption)
                .foregroundStyle(Tokens.Palette.ink2)
                .fixedSize(horizontal: false, vertical: true)
            PaywallLinks(content: content, isPurchasing: isPurchasing, alignment: .leading,
                         onRestore: onRestore, onMaybeLater: onMaybeLater)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One secondary row: "Maybe later" (when given), Restore, Terms and Privacy, each at least 44 pt.
/// Full names when they fit on one line, short names when they don't, stacked when neither fits.
/// VoiceOver always hears the full name; Voice Control accepts either.
struct PaywallLinks: View {
    let content: PaywallContent
    let isPurchasing: Bool
    let alignment: HorizontalAlignment
    let onRestore: () -> Void
    let onMaybeLater: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Space.md) { items(short: false) }
                .fixedSize(horizontal: true, vertical: false)
            HStack(spacing: Tokens.Space.md) { items(short: true) }
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: alignment, spacing: 0) { items(short: false) }
        }
        .font(Tokens.Typo.caption)
        .tint(Tokens.Palette.ink2)
    }

    @ViewBuilder private func items(short: Bool) -> some View {
        if let onMaybeLater {
            // The dismissal reads as an action, in ink; the legal links stay in ink2.
            Button(action: onMaybeLater) {
                label("Maybe later").fontWeight(.medium)
            }
            .tint(Tokens.Palette.ink)
            .disabled(isPurchasing)
        }
        Button(action: onRestore) {
            label(short ? "Restore" : "Restore purchases")
        }
        .disabled(isPurchasing)
        .named("Restore purchases", shown: short ? "Restore" : nil)
        Link(destination: content.termsURL) {
            label(short ? "Terms" : "Terms of Use")
        }
        .named("Terms of Use", shown: short ? "Terms" : nil)
        Link(destination: content.privacyURL) {
            label(short ? "Privacy" : "Privacy Policy")
        }
        .named("Privacy Policy", shown: short ? "Privacy" : nil)
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .frame(minWidth: Tokens.Space.touch, minHeight: Tokens.Space.touch)
            .contentShape(Rectangle())
    }
}

private extension View {
    /// The full name for VoiceOver, and both names for Voice Control when the label is shortened.
    @ViewBuilder func named(_ full: String, shown: String?) -> some View {
        if let shown {
            accessibilityLabel(full).accessibilityInputLabels([shown, full])
        } else {
            self
        }
    }
}

// MARK: - Private pieces

private struct PaywallColumn: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Tokens.Space.md)
            .frame(maxWidth: Tokens.Space.readingWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
    }
}

/// The sticky purchase footer: a hairline, then the offer at its own height. The hairline spans the
/// same column as the offer and the content above it, edge to edge of that column.
private struct PaywallFooterBar: View {
    let content: PaywallContent
    let plan: Plan?
    let isPurchasing: Bool
    let notice: String?
    let style: PaywallOffer.Style
    let onPurchase: (Plan) -> Void
    let onRestore: () -> Void
    let onMaybeLater: (() -> Void)?

    var body: some View {
        VStack(spacing: Tokens.Space.sm) {
            Hairline()
            PaywallOffer(content: content, plan: plan, isPurchasing: isPurchasing, notice: notice,
                         style: style, onPurchase: onPurchase, onRestore: onRestore, onMaybeLater: onMaybeLater)
        }
        .padding(.horizontal, Tokens.Space.md)
        .frame(maxWidth: Tokens.Space.readingWidth)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The eyebrow and the close button, in the content column. At least 44 pt tall even when both are
/// absent, so the headline never touches the top edge.
private struct PaywallCloseBar: View {
    let eyebrow: String?
    let onClose: (() -> Void)?

    var body: some View {
        HStack(spacing: Tokens.Space.sm) {
            if let eyebrow {
                Text(eyebrow).kitEyebrow()
            }
            Spacer(minLength: 0)
            if let onClose {
                PaywallCloseButton(action: onClose)
            }
        }
        .frame(minHeight: Tokens.Space.touch)
        .padding(.horizontal, Tokens.Space.md)
        .frame(maxWidth: Tokens.Space.readingWidth)
        .frame(maxWidth: .infinity)
    }
}

private struct PaywallIntro: View {
    let content: PaywallContent

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PaywallBenefits: View {
    let benefits: [PaywallContent.Benefit]

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.sm) {
            ForEach(Array(benefits.enumerated()), id: \.element.id) { index, benefit in
                PaywallBenefitRow(benefit: benefit).kitStagger(index: index)
            }
        }
    }
}

private struct PaywallBenefitRow: View {
    let benefit: PaywallContent.Benefit
    /// The title alone, for a short screen; VoiceOver still reads the detail.
    var titleOnly = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.sm) {
            // One fixed-width icon column, so every title starts at the same x.
            Image(systemName: benefit.systemImage)
                .font(Tokens.Typo.headline)
                .foregroundStyle(Tokens.Palette.ink2)
                .frame(width: Tokens.Space.lg)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                Text(benefit.title).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
                if !benefit.detail.isEmpty, !titleOnly {
                    Text(benefit.detail).font(Tokens.Typo.subhead).foregroundStyle(Tokens.Palette.ink2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityHint(titleOnly ? benefit.detail : "")
    }
}

private struct PaywallTrial: View {
    let plan: Plan

    var body: some View {
        if let days = plan.trialDays {
            // Real first charge date, then the billed amount and period. No reminder step.
            TrialTimeline(trialDays: days, price: plan.price, period: plan.period)
        }
    }
}

#Preview("Receipt paywall") {
    ReceiptPaywall(content: .sample, plan: SampleData.plans[0],
                   onPurchase: { _ in }, onRestore: {}, onClose: {}) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text("Sample data").kitEyebrow()
            Text("Your morning focus plan").font(Tokens.Typo.titleSerif)
            Text("Focus sessions in the morning and a short review in the evening.")
                .font(Tokens.Typo.prose)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.md)
        .kitPanel()
    }
    .kitRoot()
}

#Preview("Compact duo paywall, closed Duo", traits: .fixedLayout(width: 466, height: 678)) {
    @Previewable @State var selection = SampleData.plans[0].id

    CompactDuoPaywall(content: .sample, plans: Plan.samples, selection: $selection,
                      onPurchase: { _ in }, onRestore: {}, onClose: {}, onMaybeLater: {})
        .kitRoot()
}

#Preview("Compact duo paywall, largest text", traits: .fixedLayout(width: 466, height: 678)) {
    @Previewable @State var selection = SampleData.plans[0].id

    CompactDuoPaywall(content: .sample, plans: Plan.samples, selection: $selection,
                      onPurchase: { _ in }, onRestore: {}, onClose: {}, onMaybeLater: {})
        .kitRoot()
        .dynamicTypeSize(.accessibility5)
}
