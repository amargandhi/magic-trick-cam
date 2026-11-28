//  DetentRuler.swift
//  A horizontal ruler you scrub to set a number. A flick carries, then the ruler settles exactly on a
//  tick. Each tick is one selection click, major marks are taller and click harder, and the readout
//  above rolls in mono digits.
//
//  Layout: a readout over a fixed-height ruler (taller than 44 pt). The value under the needle is the
//  value; the binding is written once per detent. VoiceOver gets one adjustable element (swipe up or
//  down to step). Reduce Motion swaps the digits without rolling and jumps instead of gliding.

import SwiftUI

/// Snaps the resting offset to a whole number of ticks.
private nonisolated struct DetentSnap: ScrollTargetBehavior {
    let step: CGFloat
    let last: Int

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let tick = min(max((target.rect.origin.x / step).rounded(), 0), CGFloat(last))
        target.rect.origin.x = tick * step
    }
}

/// Readout formats for `DetentRuler`. Pass any `(Double) -> String` instead for your own.
public enum DetentFormat {
    /// A whole number: 8.
    public nonisolated static func count(_ value: Double) -> String {
        String(Int(value.rounded()))
    }

    /// Seconds as minutes and seconds: 2715 reads 45:15.
    public nonisolated static func time(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let minutes = total / 60
        let rest = abs(total % 60)
        return "\(minutes):\(rest < 10 ? "0" : "")\(rest)"
    }

    /// Seconds for VoiceOver: "45 minutes 15 seconds".
    public nonisolated static func spokenTime(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let minutes = total / 60
        let rest = total % 60
        let minutePart = "\(minutes) minute\(minutes == 1 ? "" : "s")"
        return rest == 0 ? minutePart : "\(minutePart) \(rest) second\(rest == 1 ? "" : "s")"
    }
}

public struct DetentRuler: View {
    private let label: String
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double
    private let majorEvery: Int
    private let unit: String?
    private let format: (Double) -> String
    private let spoken: (Double) -> String
    private let tickLabel: (Double) -> String
    @State private var index: Int
    @State private var position: ScrollPosition
    @State private var isUserScrolling = false
    @Environment(\.kitAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var tickLabelHeight = Tokens.Space.md

    private let tickWidth = Tokens.Space.sm
    private let tickHeight = Tokens.Space.lg

    /// - Parameters:
    ///   - label: what the number is ("Goal time"). Shown above the readout and read by VoiceOver.
    ///   - value: snapped to `range.lowerBound + n * step`.
    ///   - step: one detent, in the value's own unit (15 for 15 seconds, 1 for one glass).
    ///   - majorEvery: every value that is a multiple of `step * majorEvery` gets a taller, labelled
    ///     mark and a stronger click (4 with a 15 s step marks whole minutes).
    ///   - unit: a short word after the readout ("glasses"). `nil` shows none.
    ///   - format: the readout. `DetentFormat.count`, `DetentFormat.time`, or your own.
    ///   - spoken: the VoiceOver value. Defaults to `format` plus the unit.
    ///   - tickLabel: the caption under a major mark. Defaults to `format`.
    public init(_ label: String,
                value: Binding<Double>,
                in range: ClosedRange<Double>,
                step: Double = 1,
                majorEvery: Int = 5,
                unit: String? = nil,
                format: @escaping (Double) -> String = DetentFormat.count,
                spoken: ((Double) -> String)? = nil,
                tickLabel: ((Double) -> String)? = nil) {
        let step = step > 0 ? step : 1
        self.label = label
        self._value = value
        self.range = range
        self.step = step
        self.majorEvery = max(1, majorEvery)
        self.unit = unit
        self.format = format
        self.spoken = spoken ?? { [unit] number in unit.map { "\(format(number)) \($0)" } ?? format(number) }
        self.tickLabel = tickLabel ?? format
        let start = Self.index(for: value.wrappedValue, in: range, step: step)
        self._index = State(initialValue: start)
        self._position = State(initialValue: ScrollPosition(x: CGFloat(start) * Tokens.Space.sm))
    }

    private var count: Int { Int(((range.upperBound - range.lowerBound) / step).rounded(.down)) + 1 }

    private static func index(for value: Double, in range: ClosedRange<Double>, step: Double) -> Int {
        let last = Int(((range.upperBound - range.lowerBound) / step).rounded(.down))
        return min(max(Int(((value - range.lowerBound) / step).rounded()), 0), last)
    }

    private func number(at index: Int) -> Double { range.lowerBound + Double(index) * step }

    private func isMajor(_ index: Int) -> Bool {
        let multiple = number(at: index) / (step * Double(majorEvery))
        return abs(multiple - multiple.rounded()) < 0.000_1
    }

    /// The detent under the needle.
    private var current: Double { number(at: index) }

    /// Moves the ruler from code (a preset, VoiceOver, a new width). Content offset is `index * tickWidth`.
    private func move(to target: Int, animated: Bool) {
        let target = min(max(target, 0), count - 1)
        index = target
        withAnimation(animated ? Tokens.Motion.resolved(reduceMotion: reduceMotion) : nil) {
            position.scrollTo(x: CGFloat(target) * tickWidth)
        }
    }

    public var body: some View {
        VStack(spacing: Tokens.Space.sm) {
            readout
            ruler
        }
        .frame(maxWidth: Tokens.Space.readingWidth)
        .onChange(of: index) { _, new in
            let snapped = number(at: new)
            if snapped != value { value = snapped }
        }
        .onChange(of: value) { _, new in
            // A change from outside (a preset button): glide the ruler to it.
            let target = Self.index(for: new, in: range, step: step)
            if target != index { move(to: target, animated: true) }
        }
        // One click per detent, a firmer one on major marks.
        .sensoryFeedback(trigger: index) { _, new in
            isMajor(new) ? Haptics.majorTick : Haptics.select
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spoken(current))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: move(to: index + 1, animated: false)
            case .decrement: move(to: index - 1, animated: false)
            @unknown default: break
            }
        }
    }

    private var readout: some View {
        VStack(spacing: Tokens.Space.xxs) {
            Text(label).kitEyebrow()
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
                Text(format(current))
                    .font(Tokens.Typo.dataLarge)
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Palette.ink)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: current))
                if let unit {
                    Text(unit)
                        .font(Tokens.Typo.subhead)
                        .foregroundStyle(Tokens.Palette.ink2)
                }
            }
            .animation(reduceMotion ? nil : Tokens.Motion.curve(Tokens.Motion.quick), value: current)
        }
        .multilineTextAlignment(.center)
    }

    private var ruler: some View {
        GeometryReader { proxy in
            // Half the width on each side, so the first and last ticks can reach the needle, and the
            // content offset is exactly `index * tickWidth`.
            let side = max(0, (proxy.size.width - tickWidth) / 2)
            ScrollView(.horizontal) {
                // Not lazy: a lazy stack estimates widths, and the offset here must be exact.
                HStack(alignment: .top, spacing: 0) {
                    Color.clear.frame(width: side, height: tickHeight)
                    ForEach(0..<count, id: \.self) { tick($0) }
                    Color.clear.frame(width: side, height: tickHeight)
                }
            }
            .scrollIndicators(.hidden)
            // Ticks and captions fade out at both ends instead of being cut mid-glyph by the edge.
            .mask {
                let fade = min(Tokens.Space.xl / max(proxy.size.width, 1), 0.25)
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: fade),
                                       .init(color: .black, location: 1 - fade), .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            }
            // A flick carries as far as its momentum allows, then lands exactly on a tick.
            .scrollTargetBehavior(DetentSnap(step: tickWidth, last: count - 1))
            .scrollPosition($position)
            // First layout, and any new width (rotation, fold): put the value back under the needle.
            .onChange(of: side, initial: true) { move(to: index, animated: false) }
            .onScrollPhaseChange { _, phase in
                isUserScrolling = phase == .tracking || phase == .interacting || phase == .decelerating
            }
            // Only a finger (or its momentum) sets the value from the offset; moves from code set it directly.
            .onScrollGeometryChange(for: Int.self) { geometry in
                Int((geometry.contentOffset.x / tickWidth).rounded())
            } action: { _, new in
                guard isUserScrolling else { return }
                let clamped = min(max(new, 0), count - 1)
                if clamped != index { index = clamped }
            }
        }
        .frame(height: Tokens.Space.xs + tickHeight + Tokens.Space.xxs + tickLabelHeight + Tokens.Space.xs)
        .background(Tokens.Palette.sheet)
        .overlay(alignment: .top) { needle }
        .overlay {
            RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous)
                .strokeBorder(Tokens.Palette.hair, lineWidth: Tokens.Stroke.border)
        }
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous))
        // Tick captions stay readable but stop growing, so neighbours never collide.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tick(_ index: Int) -> some View {
        let major = isMajor(index)
        return VStack(spacing: Tokens.Space.xxs) {
            Rectangle()
                .fill(major ? Tokens.Palette.ink2 : Tokens.Palette.line)
                .frame(width: major ? Tokens.Stroke.selected : Tokens.Stroke.border,
                       height: major ? tickHeight : tickHeight / 2)
                .frame(height: tickHeight, alignment: .top)
            // Zero-width slot: the caption is centred on its tick and may overhang the neighbours.
            Color.clear
                .frame(height: tickLabelHeight)
                .overlay {
                    if major {
                        Text(tickLabel(number(at: index)))
                            .font(Tokens.Typo.dataSmall)
                            .monospacedDigit()
                            .foregroundStyle(Tokens.Palette.ink2)
                            .fixedSize()
                    }
                }
        }
        .frame(width: tickWidth)
        .padding(.vertical, Tokens.Space.xs)
    }

    /// Fixed at the centre; the ruler moves under it.
    private var needle: some View {
        Capsule()
            .fill(accent.fill)
            .frame(width: Tokens.Stroke.selected * 2, height: Tokens.Space.xs + tickHeight + Tokens.Space.xxs)
            .allowsHitTesting(false)
    }
}

#Preview("DetentRuler") {
    @Previewable @State var seconds = 45.0 * 60
    @Previewable @State var glasses = 8.0

    VStack(spacing: Tokens.Space.xl) {
        DetentRuler("Goal time", value: $seconds, in: (40 * 60)...(70 * 60), step: 15, majorEvery: 4,
                    format: DetentFormat.time, spoken: DetentFormat.spokenTime)
        DetentRuler("Daily goal", value: $glasses, in: 1...12, majorEvery: 4, unit: "glasses")
        PrimaryButton("Set to 50:00", kind: .secondary) { seconds = 50 * 60 }
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
