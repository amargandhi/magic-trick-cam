//  Charts.swift
//  Compact Swift Charts plots. The series is ink unless it is highlighted.

import Charts
import SwiftUI

/// An axis-free line chart for a series ordered from oldest to newest.
public struct SparklineView: View {
    private let label: String
    private let values: [Double]
    private let isHighlighted: Bool
    @Environment(\.kitAccent) private var accent

    public init(label: String, values: [Double], isHighlighted: Bool = false) {
        self.label = label
        self.values = values
        self.isHighlighted = isHighlighted
    }

    public var body: some View {
        let points = values.indices.filter { values[$0].isFinite }
        let tint = isHighlighted ? accent.fill : Tokens.Palette.ink2

        Group {
            if points.isEmpty {
                Text("No data yet")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
                    .accessibilityLabel("\(label), no data yet")
            } else {
                Chart(points, id: \.self) { index in
                    if points.count == 1 {
                        PointMark(x: .value("Day", index + 1), y: .value(label, values[index]))
                            .foregroundStyle(tint)
                    } else {
                        LineMark(x: .value("Day", index + 1), y: .value(label, values[index]))
                            .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.selected))
                            .foregroundStyle(tint)
                    }
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .accessibilityLabel(label)
            }
        }
        .frame(minHeight: Tokens.Space.touch)
    }
}

/// A bar chart for a series ordered from oldest to newest, one bar per value on a categorical x axis
/// (even, full-width bars).
///
/// Defaults suit a daily series that ends today: quiet `line` bars, the newest bar in the accent, and a
/// muted row of day initials ending in "Today" (ink3, today's in ink and semibold, so the highlight is
/// never colour alone).
public struct BarTrendView: View {
    private let label: String
    private let values: [Double]
    private let labels: [String]
    private let highlightIndex: Int?
    private let goal: Double?
    private let isHighlighted: Bool
    @Environment(\.kitAccent) private var accent

    /// - Parameters:
    ///   - labels: one x-axis label per value ("M", "T", "Today"). Repeats are fine. `nil` labels the bars
    ///     as consecutive days ending today (`BarTrendView.dayLabels(count:)`). `[]` hides the axis.
    ///   - highlightIndex: the index in `values` drawn in the accent. `nil` highlights the newest value
    ///     (today). An index outside `values` highlights nothing.
    ///   - goal: draws a dashed goal rule at this value, labelled "Goal 8" on the trailing axis.
    ///   - isHighlighted: draws every bar in the accent (overrides `highlightIndex`).
    public init(label: String, values: [Double], labels: [String]? = nil, highlightIndex: Int? = nil,
                goal: Double? = nil, isHighlighted: Bool = false) {
        self.label = label
        self.values = values
        self.labels = labels ?? Self.dayLabels(count: values.count)
        self.highlightIndex = isHighlighted ? nil : (highlightIndex ?? values.indices.last)
        self.goal = goal.flatMap { $0.isFinite ? $0 : nil }
        self.isHighlighted = isHighlighted
    }

    /// Narrow weekday initials for `count` consecutive days ending today, the last one "Today":
    /// ["S", "S", "M", "T", "W", "T", "Today"]. Follows the user's calendar and language.
    public static func dayLabels(count: Int, endingOn end: Date = .now) -> [String] {
        let calendar = Calendar.current
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<max(count, 0)).map { index in
            let offset = index - (count - 1)
            if offset == 0 { return "Today" }
            let day = calendar.date(byAdding: .day, value: offset, to: end) ?? end
            return symbols[calendar.component(.weekday, from: day) - 1]
        }
    }

    public var body: some View {
        let points = values.indices.filter { values[$0].isFinite }

        Group {
            if points.isEmpty {
                Text("No data yet")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
                    .accessibilityLabel("\(label), no data yet")
            } else {
                Chart {
                    ForEach(points, id: \.self) { index in
                        // Categorical x keyed by index, so repeated labels ("T", "S") stay separate bars.
                        BarMark(x: .value("Day", String(index)), y: .value(label, values[index]))
                            .cornerRadius(Tokens.Radius.mark)
                            .foregroundStyle(color(at: index))
                            .accessibilityLabel(axisLabel(at: index) ?? "Day \(index + 1)")
                            .accessibilityValue(values[index].formatted())
                    }
                    if let goal {
                        RuleMark(y: .value("Goal", goal))
                            .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.border, dash: [4, 4]))
                            .foregroundStyle(Tokens.Palette.ink3)
                            .accessibilityLabel("Goal")
                            .accessibilityValue(goal.formatted())
                    }
                }
                .chartXAxis {
                    if !labels.isEmpty {
                        AxisMarks { value in
                            if let key = value.as(String.self), let index = Int(key), let text = axisLabel(at: index) {
                                AxisValueLabel {
                                    Text(text)
                                        .font(index == highlightIndex ? Tokens.Typo.caption.weight(.semibold) : Tokens.Typo.caption)
                                        .foregroundStyle(index == highlightIndex ? Tokens.Palette.ink : Tokens.Palette.ink3)
                                }
                            }
                        }
                    }
                }
                .chartXAxis(labels.isEmpty ? .hidden : .automatic)
                .chartYAxis {
                    // The goal's only label sits on the trailing axis, outside the bars, never on top of one.
                    if let goal {
                        AxisMarks(position: .trailing, values: [goal]) { _ in
                            AxisValueLabel {
                                Text("Goal \(goal.formatted())")
                                    .font(Tokens.Typo.caption)
                                    .foregroundStyle(Tokens.Palette.ink3)
                            }
                        }
                    }
                }
                .chartYAxis(goal == nil ? .hidden : .automatic)
                .accessibilityLabel(label)
            }
        }
        .frame(minHeight: Tokens.Space.xxl + Tokens.Space.lg)
    }

    private func axisLabel(at index: Int) -> String? {
        labels.indices.contains(index) ? labels[index] : nil
    }

    /// Quiet `line` bars, so the chart never outweighs the screen's hero; the accent marks one bar.
    private func color(at index: Int) -> Color {
        if isHighlighted { return accent.fill }
        return index == highlightIndex ? accent.fill : Tokens.Palette.line
    }
}

/// A progress ring. The arc has round ends and animates on the kit's curve.
///
/// Prefer `init(label:value:of:unit:)`: the arc, the centre ("5 of 8") and VoiceOver all come from the
/// same two numbers, so the ring can never say 62% beside a "5 of 8" that disagrees. The `progress:`
/// initialisers show the percentage in the centre, or your own `center:` view.
public struct ProgressRingView<Center: View>: View {
    private let label: String
    private let progress: Double
    private let isHighlighted: Bool
    private let size: CGFloat
    private let center: Center?
    private let count: (value: Double, total: Double, unit: String?)?
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - size: the ring's width and height. Default 96 pt (`Space.xxl + Space.xl + Space.md`).
    ///   - center: drawn inside the ring (under it at accessibility text sizes). VoiceOver still reads
    ///     `label` and the percentage.
    public init(label: String, progress: Double, isHighlighted: Bool = false,
                size: CGFloat = Tokens.Space.xxl + Tokens.Space.xl + Tokens.Space.md,
                @ViewBuilder center: () -> Center) {
        self.init(label: label, progress: progress, isHighlighted: isHighlighted, size: size,
                  center: center(), count: nil)
    }

    /// `center == nil` shows the percentage, or "value of total" when `count` is set.
    fileprivate init(label: String, progress: Double, isHighlighted: Bool, size: CGFloat, center: Center?,
                     count: (value: Double, total: Double, unit: String?)?) {
        self.label = label
        self.progress = progress.isFinite ? min(max(progress, 0), 1) : 0
        self.isHighlighted = isHighlighted
        self.size = size
        self.center = center
        self.count = count
    }

    public var body: some View {
        let percentage = Text(progress, format: .percent.precision(.fractionLength(0)))

        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: Tokens.Space.xs) {
                    ring
                    centerContent(percentage)
                }
            } else {
                ring.overlay { centerContent(percentage).padding(stroke) }
            }
        }
        .font(Tokens.Typo.data)
        .foregroundStyle(Tokens.Palette.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spokenValue)
    }

    private var stroke: CGFloat { Tokens.Space.xs }

    /// "5 of 8 glasses, 62%" with a count; "62%" without.
    private var spokenValue: String {
        let percent = progress.formatted(.percent.precision(.fractionLength(0)))
        guard let count else { return percent }
        return "\(countText(count)), \(percent)"
    }

    private func countText(_ count: (value: Double, total: Double, unit: String?)) -> String {
        let base = "\(count.value.formatted()) of \(count.total.formatted())"
        return count.unit.map { "\(base) \($0)" } ?? base
    }

    @ViewBuilder private func centerContent(_ percentage: Text) -> some View {
        if let center {
            center
        } else if let count {
            VStack(spacing: 0) {
                Text("\(count.value.formatted()) of \(count.total.formatted())")
                    .font(Tokens.Typo.data)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: count.value))
                    .animation(reduceMotion ? nil : Tokens.Motion.curve(), value: count.value)
                if let unit = count.unit {
                    Text(unit)
                        .font(Tokens.Typo.caption)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
            }
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.7)
        } else {
            percentage
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(Tokens.Palette.line, lineWidth: stroke)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(isHighlighted ? accent.fill : Tokens.Palette.ink2,
                        style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // A zero arc would still draw a round dot.
                .opacity(progress > 0 ? 1 : 0)
        }
        .padding(stroke / 2)
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : Tokens.Motion.curve(), value: progress)
        .accessibilityHidden(true)
    }
}

public extension ProgressRingView where Center == EmptyView {
    /// A ring with the percentage in the centre.
    init(label: String, progress: Double, isHighlighted: Bool = false,
         size: CGFloat = Tokens.Space.xxl + Tokens.Space.xl + Tokens.Space.md) {
        self.init(label: label, progress: progress, isHighlighted: isHighlighted, size: size, center: nil, count: nil)
    }

    /// A ring for a count toward a total: the arc is `value / total` and the centre reads "5 of 8" with
    /// the unit under it, all from the same two numbers. VoiceOver: "5 of 8 glasses, 62%".
    /// - Parameters:
    ///   - value: how many so far. May exceed `total`; the arc stays full.
    ///   - total: the goal. Zero or less draws an empty ring.
    ///   - unit: a plural noun shown under the count ("glasses"), or `nil`.
    init(label: String, value: Double, of total: Double, unit: String? = nil, isHighlighted: Bool = false,
         size: CGFloat = Tokens.Space.xxl + Tokens.Space.xl + Tokens.Space.md) {
        let progress = total > 0 ? value / total : 0
        self.init(label: label, progress: progress, isHighlighted: isHighlighted, size: size, center: nil,
                  count: (value, total, unit))
    }
}

#Preview("Charts") {
    ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.lg) {
            Text("Sample data").kitEyebrow()
            SparklineView(label: "Focus minutes", values: SampleData.dailyFocusMinutes, isHighlighted: true)
            // Defaults: quiet bars, today in the accent, day initials ending in "Today".
            BarTrendView(label: "Focus minutes", values: Array(SampleData.dailyFocusMinutes.suffix(7)), goal: 30)
            HStack(spacing: Tokens.Space.lg) {
                ProgressRingView(label: "Weekly goal", progress: 0.72, isHighlighted: true)
                ProgressRingView(label: "Glasses today", value: 5, of: 8, unit: "glasses", isHighlighted: true,
                                 size: Tokens.Space.xxl * 2)
            }
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}
