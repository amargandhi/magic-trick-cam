//  ScrubChart.swift
//  A line or area chart you scrub with a finger. A vertical rule and a point marker follow the touch
//  exactly, one selection click lands per data point crossed (not per pixel), and the headline number
//  above changes in place in mono digits.
//
//  Layout: a readout (title, value, the point's label) over the plot. At rest the readout shows the
//  latest point; lifting the finger returns to it. One accent draws the line and the selection; the
//  goal rule is dashed ink. VoiceOver gets one adjustable element (swipe up or down to step through
//  the points) and an audio graph. Reduce Motion swaps the digits without rolling.

import Accessibility
import Charts
import SwiftUI

/// One value on a `ScrubChart`, oldest first. `label` is what the readout shows under the number
/// while this point is selected ("Mon 23 Nov").
public struct ScrubPoint: Hashable, Sendable {
    public let label: String
    public let value: Double

    public nonisolated init(_ label: String, _ value: Double) {
        self.label = label
        self.value = value
    }
}

/// The audio graph. It holds strings and numbers only, so VoiceOver can build it off the main actor.
private nonisolated struct ScrubAudioGraph: AXChartDescriptorRepresentable, Sendable {
    let title: String
    let labels: [String]
    let values: [Double]
    let spoken: [String]
    let unit: String?

    func makeChartDescriptor() -> AXChartDescriptor {
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let xAxis = AXCategoricalDataAxisDescriptor(title: "Point", categoryOrder: labels)
        let yAxis = AXNumericDataAxisDescriptor(title: unit ?? title,
                                                range: low...(high > low ? high : low + 1),
                                                gridlinePositions: []) { @Sendable value in
            value.formatted(.number.precision(.fractionLength(0...1)))
        }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true, dataPoints: values.indices.map {
            AXDataPoint(x: labels[$0], y: values[$0], additionalValues: [], label: spoken[$0])
        })
        return AXChartDescriptor(title: title, summary: nil, xAxis: xAxis, yAxis: yAxis,
                                 additionalAxes: [], series: [series])
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}

public struct ScrubChart: View {
    public enum Style: Sendable { case line, area }

    private let title: String
    private let points: [ScrubPoint]
    private let style: Style
    private let goal: Double?
    private let unit: String?
    private let format: (Double) -> String
    private let spoken: (Double) -> String
    /// The finger's continuous x position while scrubbing; `nil` at rest.
    @State private var touchX: Double?
    /// A point held from code or by VoiceOver.
    @State private var pinned: Int?
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - title: what the series is ("Focus minutes"). Shown above the readout and read by VoiceOver.
    ///   - points: oldest first. Values that are not finite are dropped.
    ///   - style: `.line`, or `.area` for a filled series that starts at zero.
    ///   - goal: draws a dashed rule at this value, labelled "Goal 30" on the trailing axis.
    ///   - unit: a short word after the readout ("min"). `nil` shows none.
    ///   - format: the readout. `DetentFormat.count`, `DetentFormat.time`, `RollingFormat`, or your own.
    ///   - spoken: the VoiceOver value. Defaults to `format` plus the unit.
    ///   - selectedIndex: a point to hold selected until the first touch. `nil` rests on the latest.
    public init(_ title: String,
                points: [ScrubPoint],
                style: Style = .line,
                goal: Double? = nil,
                unit: String? = nil,
                format: @escaping (Double) -> String = DetentFormat.count,
                spoken: ((Double) -> String)? = nil,
                selectedIndex: Int? = nil) {
        let points = points.filter { $0.value.isFinite }
        self.title = title
        self.points = points
        self.style = style
        self.goal = goal.flatMap { $0.isFinite ? $0 : nil }
        self.unit = unit
        self.format = format
        self.spoken = spoken ?? { [unit] number in unit.map { "\(format(number)) \($0)" } ?? format(number) }
        self._pinned = State(initialValue: selectedIndex.flatMap { points.indices.contains($0) ? $0 : nil })
    }

    private var last: Int { points.count - 1 }

    /// The touch snapped to the nearest data point. The haptic and the readout both key on this.
    private var scrubbed: Int? {
        guard let touchX, !points.isEmpty else { return nil }
        return min(max(Int(touchX.rounded()), 0), last)
    }

    private var selected: Int? { scrubbed ?? pinned }

    /// The point the readout shows: the selection, or the latest at rest.
    private var shown: Int { selected ?? last }

    public var body: some View {
        if points.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                Text(title).kitEyebrow()
                Text("No data yet")
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: Tokens.Space.sm) {
                readout
                plot
            }
            .frame(maxWidth: Tokens.Space.readingWidth)
            // One click per data point crossed; none when the finger lifts.
            .sensoryFeedback(trigger: scrubbed) { _, new in new == nil ? nil : Haptics.select }
            .onChange(of: scrubbed) { _, new in
                if new != nil { pinned = nil }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(spokenPoint(shown))
            .accessibilityHint(goal.map { "Goal \(spoken($0))" } ?? "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: pinned = min(shown + 1, last)
                case .decrement: pinned = max(shown - 1, 0)
                @unknown default: break
                }
            }
            .accessibilityChartDescriptor(ScrubAudioGraph(title: title,
                                                          labels: points.indices.map { "\($0 + 1). \(points[$0].label)" },
                                                          values: points.map(\.value),
                                                          spoken: points.indices.map(spokenPoint),
                                                          unit: unit))
        }
    }

    private func spokenPoint(_ index: Int) -> String {
        "\(spoken(points[index].value)), \(points[index].label)"
    }

    private var readout: some View {
        let value = points[shown].value
        return VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            Text(title).kitEyebrow()
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
                Text(format(value))
                    .font(Tokens.Typo.dataLarge)
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Palette.ink)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: value))
                if let unit {
                    Text(unit)
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
            }
            .animation(reduceMotion ? nil : Tokens.Motion.curve(Tokens.Motion.quick), value: shown)
            // The label swaps with no animation, so it never lags the finger.
            Text(points[shown].label)
                .font(Tokens.Typo.caption)
                .monospacedDigit()
                .foregroundStyle(selected == nil ? Tokens.Palette.ink2 : accent.fill)
        }
    }

    private var plot: some View {
        Chart {
            ForEach(points.indices, id: \.self) { index in
                let x = PlottableValue.value("Point", Double(index))
                let y = PlottableValue.value(title, points[index].value)
                if points.count == 1 {
                    PointMark(x: x, y: y).foregroundStyle(accent.fill)
                } else {
                    if style == .area {
                        // A flat wash of the accent: no gradients in the kit.
                        AreaMark(x: x, y: y)
                            .interpolationMethod(.monotone)
                            .foregroundStyle(accent.soft)
                    }
                    LineMark(x: x, y: y)
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.selected + 0.5, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(accent.fill)
                }
            }
            if let goal {
                RuleMark(y: .value("Goal", goal))
                    .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.border, dash: [4, 4]))
                    .foregroundStyle(Tokens.Palette.ink3)
            }
            if let selected {
                // Never animated: the rule sits on the snapped point the moment the finger crosses to it.
                RuleMark(x: .value("Point", Double(selected)))
                    .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.border))
                    .foregroundStyle(accent.fill.opacity(0.5))
                PointMark(x: .value("Point", Double(selected)), y: .value(title, points[selected].value))
                    .symbol {
                        Circle()
                            .fill(accent.fill)
                            .frame(width: Tokens.Space.sm, height: Tokens.Space.sm)
                            .overlay { Circle().strokeBorder(Tokens.Palette.sheet, lineWidth: 2) }
                    }
            }
        }
        .chartXSelection(value: $touchX)
        .chartXScale(domain: 0...Double(max(last, 1)))
        .chartYScale(domain: .automatic(includesZero: style == .area))
        .chartXAxis {
            // First and last labels only, pinned to the plot's edges.
            AxisMarks(values: last > 0 ? [0.0, Double(last)] : [0.0]) { mark in
                if let x = mark.as(Double.self) {
                    let index = min(max(Int(x.rounded()), 0), last)
                    AxisValueLabel(anchor: index == 0 ? .topLeading : .topTrailing, horizontalSpacing: 0) {
                        Text(points[index].label)
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink3)
                    }
                }
            }
        }
        .chartYAxis {
            if let goal {
                AxisMarks(position: .trailing, values: [goal]) { _ in
                    AxisValueLabel {
                        Text("Goal \(format(goal))")
                            .font(Tokens.Typo.caption)
                            .foregroundStyle(Tokens.Palette.ink2)
                    }
                }
            }
        }
        .chartYAxis(goal == nil ? .hidden : .automatic)
        .transaction { $0.animation = nil }
        .frame(height: Tokens.Space.xxl * 3)
        // Axis captions stay readable but stop growing, so they never crowd the plot.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

#Preview("ScrubChart") {
    let points = SampleData.focusPoints()

    ScrollView {
        VStack(spacing: Tokens.Space.xl) {
            ScrubChart("Focus minutes", points: points, goal: 30, unit: "min")
            ScrubChart("Focus minutes", points: points, style: .area, unit: "min", selectedIndex: 9)
                .kitAccent(.teal)
        }
        .padding(Tokens.Space.md)
    }
    .kitRoot()
}
