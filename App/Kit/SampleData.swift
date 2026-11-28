//  SampleData.swift
//  Placeholder fixtures for previews and demo mode.

import SwiftUI

public enum SampleData {
    /// Focus minutes over 30 consecutive days, oldest first.
    public static let dailyFocusMinutes: [Double] = [
        12, 18, 16, 24, 21, 8, 0,
        17, 23, 26, 19, 28, 12, 9,
        24, 29, 21, 32, 34, 14, 10,
        27, 33, 36, 24, 38, 16, 12,
        31, 37,
    ]

    /// "Sat 28 Nov" for `count` consecutive days ending on `end`, oldest first, from the real calendar,
    /// so sample charts never show a weekday that does not match its date.
    public static func dateLabels(count: Int, endingOn end: Date = .now) -> [String] {
        let calendar = Calendar.current
        return (0..<max(count, 0)).map { index in
            let day = calendar.date(byAdding: .day, value: index - (count - 1), to: end) ?? end
            return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
    }

    /// The last `count` focus-minute values as scrub points labelled with real dates ending today.
    public static func focusPoints(count: Int = 14) -> [ScrubPoint] {
        let values = Array(dailyFocusMinutes.suffix(count))
        return zip(dateLabels(count: values.count), values).map { ScrubPoint($0, $1) }
    }

    /// Placeholder prices for demo mode. Use localized product prices in live purchase flows.
    public static let plans = Plan.samples + [
        Plan(id: "sample.quarterly", name: "Quarterly", price: "£14.99", period: "quarter",
             equivalent: "£5.00 per month"),
    ]

    /// A completed quiz using the IDs in OnboardingStep.samples.
    public static let onboardingAnswers: [String: Set<String>] = [
        "goal": ["focus"],
        "time": ["morning", "evening"],
        "level": ["some"],
    ]
}

#Preview("Sample data") {
    @Previewable @State var selection = SampleData.plans[0].id

    ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.md) {
            Text("Sample data").kitEyebrow()
            SparklineView(label: "Focus minutes", values: SampleData.dailyFocusMinutes)
            PlanPicker(plans: SampleData.plans, selection: $selection)
            ForEach(OnboardingStep.samples) { step in
                let answers = SampleData.onboardingAnswers[step.id, default: []]
                let titles = step.options.filter { answers.contains($0.id) }.map(\.title)
                LabeledContent(step.title, value: titles.joined(separator: ", "))
                    .font(Tokens.Typo.body)
                    .accessibilityElement(children: .combine)
            }
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}
