//  TrialTimeline.swift
//  "Today / Day 7 first payment". Tells the user exactly when and how much they
//  will be charged, before they commit. The billed amount and period are the
//  most prominent text (App Store guideline 3.1.2).
//
//  There is no reminder step unless the caller passes `reminderDay:`. Pass it
//  only if the app really schedules that notification.

import SwiftUI

public struct TrialTimeline: View {
    public struct Step: Identifiable, Hashable, Sendable {
        public enum State: Sendable { case now, upcoming, charge }
        public let id: Int
        /// Marker: "Today", "Day 5".
        public var marker: String
        /// Date: "28 Nov".
        public var date: String?
        public var title: String
        /// Billed amount and period: "£39.99 per year". Shown in `Typo.data` (tabular figures, ink) as
        /// the timeline's only price. Set it on the `.charge` step.
        public var amount: String?
        public var detail: String
        public var state: State

        public init(id: Int, marker: String, date: String? = nil, title: String, amount: String? = nil,
                    detail: String, state: State) {
            self.id = id
            self.marker = marker
            self.date = date
            self.title = title
            self.amount = amount
            self.detail = detail
            self.state = state
        }
    }

    private let steps: [Step]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    public init(steps: [Step]) {
        self.steps = steps
    }

    /// The standard steps for a free trial: today, then the first payment on its
    /// real date (start plus `trialDays`) with the renewal price and period.
    /// - Parameters:
    ///   - trialDays: trial length; the first payment lands on this day.
    ///   - price: the localised billed amount, e.g. "£39.99".
    ///   - period: the billing period as a noun, e.g. "year" or "month".
    ///   - reminderDay: adds a reminder step on this day. Pass it only if the app really
    ///     schedules that notification. Ignored unless it falls between day 1 and the
    ///     day before the first payment.
    public init(trialDays: Int = 7, price: String, period: String, reminderDay: Int? = nil,
                startingFrom start: Date = .now) {
        let calendar = Calendar.current
        func day(_ offset: Int) -> Date {
            calendar.date(byAdding: .day, value: offset, to: start) ?? start
        }
        func short(_ offset: Int) -> String {
            day(offset).formatted(.dateTime.day().month(.abbreviated))
        }
        let chargeDate = day(trialDays).formatted(.dateTime.day().month(.wide).year())

        var steps = [
            Step(id: 0, marker: "Today", date: short(0), title: "Full access starts",
                 detail: "Everything is unlocked. You pay nothing today.", state: .now),
        ]
        if let reminderDay, reminderDay >= 1, reminderDay < trialDays {
            steps.append(Step(id: 1, marker: "Day \(reminderDay)", date: short(reminderDay), title: "We remind you",
                              detail: "We send you a notification before your first payment.", state: .upcoming))
        }
        steps.append(Step(id: 2, marker: "Day \(trialDays)", date: short(trialDays), title: "First payment",
                          amount: "\(price) per \(period)",
                          detail: "Charged on \(chargeDate), then renews at \(price) per \(period) until you cancel. "
                              + "Cancel in Settings at least 24 hours before then to pay nothing.",
                          state: .charge))
        self.steps = steps
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                row(step, isLast: index == steps.count - 1)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : Tokens.Space.xs)
                    .animation(Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion)
                        .delay(reduceMotion ? 0 : Double(index) * 0.08), value: shown)
            }
        }
        .onAppear { shown = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Trial timeline")
    }

    private func row(_ step: Step, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.sm) {
            VStack(spacing: Tokens.Space.xxs) {
                bead(step.state)
                if !isLast {
                    Rectangle()
                        .fill(Tokens.Palette.line)
                        .frame(width: Tokens.Stroke.border)
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(.bottom, isLast ? 0 : Tokens.Space.xxs)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
                    Text(step.marker)
                        .font(Tokens.Typo.dataSmall.weight(.medium))
                        .foregroundStyle(Tokens.Palette.ink)
                    if let date = step.date {
                        Text(date)
                            .font(Tokens.Typo.dataSmall)
                            .foregroundStyle(Tokens.Palette.ink3)
                    }
                }
                Text(step.title)
                    .font(Tokens.Typo.headline)
                    .foregroundStyle(Tokens.Palette.ink)
                if let amount = step.amount {
                    // The billed amount and period: the only price in the timeline, at the size of the step
                    // titles. At 28 pt it was the loudest text on every paywall it sat on.
                    Text(amount)
                        .font(Tokens.Typo.data)
                        .foregroundStyle(Tokens.Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(step.detail)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : Tokens.Space.md)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(step.marker)\(step.date.map { ", \($0)" } ?? ""): \(step.title). "
            + "\(step.amount.map { "\($0). " } ?? "")\(step.detail)")
    }

    // Three shapes, so the steps differ without colour.
    @ViewBuilder private func bead(_ state: Step.State) -> some View {
        switch state {
        case .now: Bead(.filled)
        case .upcoming: Bead(.ring)
        case .charge: Bead(.dashed)
        }
    }
}

#Preview("TrialTimeline") {
    VStack(alignment: .leading, spacing: Tokens.Space.xl) {
        TrialTimeline(price: "£39.99", period: "year")
        // Only when the app really schedules this notification.
        TrialTimeline(price: "£39.99", period: "year", reminderDay: 5)
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
