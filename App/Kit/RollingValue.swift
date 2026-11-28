//  RollingValue.swift
//  A number that rolls to its new value in place. Only the digits that changed move, in the direction
//  of the change, and mono tabular figures keep the width steady so nothing beside it jitters.
//
//  Layout: an optional eyebrow label over the value, its unit and an optional delta chip on one
//  baseline. The chip carries a sign and an arrow, so direction never rests on colour alone. One
//  haptic per change. VoiceOver reads one element: the label, then the formatted value and the delta.
//  Reduce Motion swaps the digits without rolling.

import SwiftUI

/// Readout formats for `RollingValue` (and `DetentRuler`, `ScrubChart`). `DetentFormat.time` gives mm:ss.
public enum RollingFormat {
    /// A whole number with grouping: 12,480.
    public nonisolated static func integer(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }

    /// Money in the given currency, formatted for the user's locale: £128.40.
    public nonisolated static func currency(code: String) -> (Double) -> String {
        { value in value.formatted(.currency(code: code)) }
    }

    /// A share of one as a whole percentage: 0.42 reads 42%.
    public nonisolated static func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }
}

public struct RollingValue: View {
    public enum Size: Sendable { case large, regular }

    private let label: String?
    private let value: Double
    private let unit: String?
    private let delta: Double?
    private let lowerIsBetter: Bool
    private let size: Size
    private let haptic: SensoryFeedback?
    private let format: (Double) -> String
    private let deltaFormat: (Double) -> String
    private let spoken: (Double) -> String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - label: what the number is ("Saved this month"). Shown above it and read by VoiceOver.
    ///   - value: the number. Change it and the digits roll; no `withAnimation` needed.
    ///   - unit: a short word after the value ("glasses"). `nil` shows none.
    ///   - delta: the change to show in a chip (+12 or −3). `nil` shows no chip.
    ///   - lowerIsBetter: a falling delta is the good direction (a race time). Colours the chip.
    ///   - haptic: played once per change. `nil` for silence (a value that ticks every second).
    ///   - format: `RollingFormat.integer`, `RollingFormat.currency(code:)`, `DetentFormat.time`, or your own.
    ///   - deltaFormat: formats the delta's magnitude. Defaults to `format`.
    ///   - spoken: the VoiceOver value. Defaults to `format` plus the unit.
    public init(_ label: String? = nil,
                value: Double,
                unit: String? = nil,
                delta: Double? = nil,
                lowerIsBetter: Bool = false,
                size: Size = .large,
                haptic: SensoryFeedback? = Haptics.select,
                format: @escaping (Double) -> String = RollingFormat.integer,
                deltaFormat: ((Double) -> String)? = nil,
                spoken: ((Double) -> String)? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.delta = delta.flatMap { $0.isFinite ? $0 : nil }
        self.lowerIsBetter = lowerIsBetter
        self.size = size
        self.haptic = haptic
        self.format = format
        self.deltaFormat = deltaFormat ?? format
        self.spoken = spoken ?? { [unit] number in unit.map { "\(format(number)) \($0)" } ?? format(number) }
    }

    public var body: some View {
        // At accessibility sizes the delta chip moves under the value, so the row never runs wider than
        // its column.
        let row = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Space.xs))
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            if let label { Text(label).kitEyebrow() }
            row {
                Text(format(value))
                    .font(size == .large ? Tokens.Typo.dataLarge : Tokens.Typo.data)
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Palette.ink)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: value))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let unit {
                    Text(unit)
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
                if let delta { chip(delta) }
            }
        }
        .animation(reduceMotion ? nil : Tokens.Motion.curve(Tokens.Motion.base), value: value)
        .animation(reduceMotion ? nil : Tokens.Motion.curve(Tokens.Motion.base), value: delta)
        .sensoryFeedback(trigger: value) { _, _ in haptic }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? spokenValue)
        .accessibilityValue(label == nil ? "" : spokenValue)
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// "£128.40, up £12.50".
    private var spokenValue: String {
        guard let delta, delta != 0 else { return spoken(value) }
        return "\(spoken(value)), \(delta > 0 ? "up" : "down") \(deltaFormat(abs(delta)))"
    }

    private func chip(_ delta: Double) -> some View {
        let isGood = lowerIsBetter ? delta < 0 : delta > 0
        let tint = delta == 0 ? Tokens.Palette.ink2 : (isGood ? Tokens.Palette.positive : Tokens.Palette.negative)
        let sign = delta == 0 ? "" : (delta > 0 ? "+" : "\u{2212}")
        return HStack(spacing: Tokens.Space.xxs) {
            if delta != 0 {
                Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(Tokens.Typo.eyebrow.weight(.bold))
                    .contentTransition(.symbolEffect(.replace))
            }
            Text(sign + deltaFormat(abs(delta)))
                .font(Tokens.Typo.dataSmall.weight(.medium))
                .monospacedDigit()
                .contentTransition(reduceMotion ? .identity : .numericText(value: delta))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, Tokens.Space.xs)
        .padding(.vertical, Tokens.Space.xxs)
        .background(Tokens.Palette.soft, in: Capsule())
        .overlay { Capsule().strokeBorder(Tokens.Palette.hair, lineWidth: Tokens.Stroke.border) }
        .fixedSize()
    }
}

#Preview("RollingValue") {
    @Previewable @State var saved = 128.4
    @Previewable @State var seconds = 45.0 * 60
    @Previewable @State var steps = 12_480.0

    VStack(alignment: .leading, spacing: Tokens.Space.lg) {
        RollingValue("Saved this month", value: saved, delta: 12.5, format: RollingFormat.currency(code: "GBP"))
        RollingValue("Best time", value: seconds, delta: seconds - 45 * 60 - 20, lowerIsBetter: true,
                     format: DetentFormat.time, spoken: DetentFormat.spokenTime)
        RollingValue("Today", value: steps, unit: "steps", size: .regular)
        PrimaryButton("Change", kind: .secondary) {
            saved += 12.5
            seconds -= 20
            steps += 317
        }
    }
    .padding(Tokens.Space.md)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .kitRoot()
}
