//  ProgressDial.swift
//  A ring that fills to `value` (0 to 1) with the figure in mono at its centre. Rendered inside Adapty
//  flows as the `progress_dial` custom element (see FlowCustomElements.swift) and usable anywhere.

import SwiftUI

struct ProgressDial: View {
    let value: Double
    var label = ""
    var onTap: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        VStack(spacing: Tokens.Space.xs) {
            ZStack {
                Circle()
                    .stroke(Tokens.Palette.hair, lineWidth: Layout.dialStroke)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(Tokens.Palette.ink, style: StrokeStyle(lineWidth: Layout.dialStroke, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(percent)
                    .font(Tokens.Typo.dataLarge)
                    .monospacedDigit()
                    .foregroundStyle(Tokens.Palette.ink)
            }
            .frame(width: Layout.dialSize, height: Layout.dialSize)
            if !label.isEmpty {
                Text(label)
                    .font(Tokens.Typo.caption)
                    .foregroundStyle(Tokens.Palette.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .onAppear { animate(to: clamped) }
        .onChange(of: value) { animate(to: clamped) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label.isEmpty ? "Progress" : label)
        .accessibilityValue(percent)
        .accessibilityAddTraits(onTap == nil ? [] : .isButton)
    }

    private var clamped: Double { min(max(value, 0), 1) }

    private var percent: String {
        clamped.formatted(.percent.precision(.fractionLength(0)))
    }

    private func animate(to target: Double) {
        withAnimation(Tokens.Motion.resolved(Tokens.Motion.slow, reduceMotion: reduceMotion)) { shown = target }
    }
}

#Preview {
    ProgressDial(value: 0.49, label: "Saved with annual")
        .padding(Tokens.Space.xl)
        .appRoot()
}
