//  PlanPicker.swift
//  Subscription plan cards. The billed amount is the most prominent price
//  (App Store guideline 3.1.2); per-month equivalents and savings are subordinate.

import SwiftUI

/// One purchasable plan. Fill every string from StoreKit / Adapty products
/// (localised `displayPrice`), never from hard-coded prices.
public struct Plan: Identifiable, Hashable, Sendable {
    /// Product identifier.
    public let id: String
    /// "Annual", "Monthly".
    public var name: String
    /// The amount actually billed each period, localised: "£39.99".
    public var price: String
    /// The billing period as a noun: "year", "month".
    public var period: String
    /// Optional subordinate breakdown: "£3.33 per month".
    public var equivalent: String?
    /// Optional savings badge: "Save 44%". Must be true against the other plan.
    public var badge: String?
    /// Length of the free trial in days, if the user is eligible.
    public var trialDays: Int?

    public init(id: String, name: String, price: String, period: String,
                equivalent: String? = nil, badge: String? = nil, trialDays: Int? = nil) {
        self.id = id
        self.name = name
        self.price = price
        self.period = period
        self.equivalent = equivalent
        self.badge = badge
        self.trialDays = trialDays
    }

    /// Placeholder plans for previews and the gallery. Not real prices.
    public static let samples: [Plan] = [
        Plan(id: "sample.annual", name: "Annual", price: "£39.99", period: "year",
             equivalent: "£3.33 per month", badge: "Save 44%", trialDays: 7),
        Plan(id: "sample.monthly", name: "Monthly", price: "£5.99", period: "month"),
    ]
}

public struct PlanPicker: View {
    private let plans: [Plan]
    @Binding private var selection: Plan.ID
    private let axis: Axis
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter axis: `.vertical` stacks full-width rows (default, safest);
    ///   `.horizontal` puts cards side by side and falls back to rows at accessibility sizes.
    ///   At accessibility sizes every card stacks its content (check, name, price) whatever the axis.
    public init(plans: [Plan], selection: Binding<Plan.ID>, axis: Axis = .vertical) {
        self.plans = plans
        self._selection = selection
        self.axis = axis
    }

    public var body: some View {
        let sideBySide = axis == .horizontal && !typeSize.isAccessibilitySize
        // At accessibility sizes each card stacks its content too (check and savings, name, price):
        // a row of name and price would squeeze both at the largest text.
        let stacked = sideBySide || typeSize.isAccessibilitySize
        let layout = sideBySide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Space.sm))
            : AnyLayout(VStackLayout(spacing: Tokens.Space.sm))
        layout {
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                PlanCard(plan: plan, isSelected: plan.id == selection, stacked: stacked) {
                    selection = plan.id
                }
                .kitStagger(index: index)
            }
        }
        // Side by side, every card takes the height of the tallest one (cards fill `maxHeight: .infinity`
        // inside a row that is only as tall as its tallest card's ideal height). Stacked rows take their own.
        .fixedSize(horizontal: false, vertical: stacked)
        .sensoryFeedback(Tokens.Haptic.select, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose a plan")
    }
}

private struct PlanCard: View {
    let plan: Plan
    let isSelected: Bool
    let stacked: Bool
    let select: () -> Void
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The selection check grows with the text, so it never sits at 20 pt beside 60 pt names.
    @ScaledMetric(relativeTo: .headline) private var beadSize = Tokens.Space.lg - Tokens.Space.xxs

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
        Button(action: select) {
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: Tokens.Space.sm) {
                        HStack { Bead(isSelected ? .check : .ring, size: beadSize); Spacer(minLength: 0); badge }
                        name
                        priceBlock(alignment: .leading)
                    }
                } else {
                    HStack(alignment: .center, spacing: Tokens.Space.sm) {
                        Bead(isSelected ? .check : .ring, size: beadSize)
                        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: Tokens.Space.xs) { name; badge }
                                VStack(alignment: .leading, spacing: Tokens.Space.xxs) { name; badge }
                            }
                            if let trial = plan.trialDays {
                                Text("\(trial)-day free trial")
                                    .font(Tokens.Typo.caption)
                                    .foregroundStyle(Tokens.Palette.ink3)
                            }
                        }
                        Spacer(minLength: Tokens.Space.xs)
                        priceBlock(alignment: .trailing)
                    }
                }
            }
            .padding(Tokens.Space.md)
            .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch, maxHeight: stacked ? .infinity : nil,
                   alignment: stacked ? .topLeading : .leading)
            .background(isSelected ? accent.soft : Tokens.Palette.sheet, in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? accent.fill : Tokens.Palette.line,
                                   lineWidth: isSelected ? Tokens.Stroke.selected : Tokens.Stroke.border)
            }
            .contentShape(shape)
        }
        .buttonStyle(KitPressStyle())
        .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var name: some View {
        Text(plan.name).font(Tokens.Typo.headline).foregroundStyle(Tokens.Palette.ink)
    }

    @ViewBuilder private var badge: some View {
        if let badge = plan.badge {
            // Sentence case, no tracking: "Save 44%". Quiet caption in ink2, never louder than the price;
            // the accent stays on the selection check, the border and the primary action.
            Text(badge)
                .font(Tokens.Typo.caption)
                .foregroundStyle(Tokens.Palette.ink2)
        }
    }

    private func priceBlock(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: Tokens.Space.xxs) {
            // The billed amount: largest price on the card.
            Text(plan.price)
                .font(Tokens.Typo.data)
                .foregroundStyle(Tokens.Palette.ink)
            Text("per \(plan.period)")
                .font(Tokens.Typo.caption)
                .foregroundStyle(Tokens.Palette.ink2)
            if let equivalent = plan.equivalent {
                Text(equivalent)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
            }
        }
    }

    private var spoken: String {
        var parts = ["\(plan.name), \(plan.price) per \(plan.period)"]
        if let equivalent = plan.equivalent { parts.append(equivalent) }
        if let badge = plan.badge { parts.append(badge) }
        if let trial = plan.trialDays { parts.append("\(trial)-day free trial") }
        return parts.joined(separator: ", ")
    }
}

#Preview("PlanPicker") {
    @Previewable @State var selection = Plan.samples[0].id
    VStack(spacing: Tokens.Space.lg) {
        PlanPicker(plans: Plan.samples, selection: $selection)
        PlanPicker(plans: Plan.samples, selection: $selection, axis: .horizontal)
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
