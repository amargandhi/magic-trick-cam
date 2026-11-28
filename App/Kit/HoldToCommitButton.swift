//  HoldToCommitButton.swift
//  Press and hold to commit. The capsule fills with the accent while held, taps rise under the finger,
//  and a success haptic lands when it is full. Letting go early drains the fill and nothing happens.
//
//  A hold is invisible, so the title must say it ("Hold to commit"). With VoiceOver or Switch Control
//  a plain activation (double-tap) commits immediately, and the hint says so.
//  Never put a purchase behind this: the system payment sheet is that confirmation.

import SwiftUI

public struct HoldToCommitButton: View {
    private let title: String
    private let committedTitle: String
    private let systemImage: String
    private let holdDuration: Double
    @Binding private var isCommitted: Bool
    private let onCommit: () -> Void

    @State private var progress = 0.0
    @State private var isPressing = false
    @State private var step = 0
    @State private var commits = 0
    @Environment(\.kitAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let rampSteps = 5

    /// - Parameters:
    ///   - title: says how to use it, as a verb phrase: "Hold to commit".
    ///   - committedTitle: shown once committed.
    ///   - holdDuration: seconds of holding before it commits.
    ///   - isCommitted: `true` after a full hold. Set it back to `false` to reset the button.
    ///   - onCommit: called once per commit.
    public init(_ title: String = "Hold to commit",
                committedTitle: String = "Committed",
                systemImage: String = "hand.tap",
                holdDuration: Double = 0.9,
                isCommitted: Binding<Bool>,
                onCommit: @escaping () -> Void = {}) {
        self.title = title
        self.committedTitle = committedTitle
        self.systemImage = systemImage
        self.holdDuration = max(0.2, holdDuration)
        self._isCommitted = isCommitted
        self.onCommit = onCommit
    }

    public var body: some View {
        let shape = Capsule()
        let fill = isCommitted ? 1 : progress
        label(isEnabled ? Tokens.Palette.ink : Tokens.Palette.ink3)
            .background(isEnabled ? Tokens.Palette.sheet : Tokens.Palette.soft)
            .overlay {
                // The same label in `accent.on` over the accent, revealed from the leading edge, so the
                // text stays legible on both sides of the moving fill.
                label(accent.on)
                    .background(accent.fill)
                    .mask(alignment: .leading) {
                        Rectangle().scaleEffect(x: fill, anchor: .leading)
                    }
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Tokens.Palette.line, lineWidth: Tokens.Stroke.border) }
            .contentShape(shape)
            .scaleEffect(isPressing && !reduceMotion ? 0.98 : 1)
            .animation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion), value: isPressing)
            .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: Tokens.Space.xxl) {
                commit()
            } onPressingChanged: { pressing in
                guard !isCommitted else { return }
                isPressing = pressing
                if pressing {
                    // Linear: the fill is a clock for the hold, not a transition. It runs under Reduce Motion too.
                    withAnimation(.linear(duration: holdDuration)) { progress = 1 }
                } else {
                    step = 0
                    withAnimation(Tokens.Motion.resolved(Tokens.Motion.quick, reduceMotion: reduceMotion)) { progress = 0 }
                }
            }
            .allowsHitTesting(isEnabled && !isCommitted)
            .task(id: isPressing) {
                // Rising taps while held. Ends when the finger lifts.
                guard isPressing else { return }
                for next in 1...Self.rampSteps {
                    try? await Task.sleep(for: .seconds(holdDuration / Double(Self.rampSteps + 1)))
                    if Task.isCancelled { return }
                    step = next
                }
            }
            .sensoryFeedback(trigger: step) { _, new in
                new > 0 ? Haptics.ramp(new, of: Self.rampSteps) : nil
            }
            .sensoryFeedback(Tokens.Haptic.success, trigger: commits)
            .onChange(of: isCommitted) { _, committed in
                if !committed {
                    progress = 0
                    step = 0
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isCommitted ? committedTitle : title)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isCommitted ? "" : "Double-tap commits straight away.")
            .accessibilityAction { commit() }
    }

    private func commit() {
        guard isEnabled, !isCommitted else { return }
        isPressing = false
        progress = 1
        isCommitted = true
        commits += 1
        onCommit()
    }

    private func label(_ color: Color) -> some View {
        HStack(spacing: Tokens.Space.xs) {
            Image(systemName: isCommitted ? "checkmark" : systemImage)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            Text(isCommitted ? committedTitle : title)
        }
        .font(Tokens.Typo.headline)
        .multilineTextAlignment(.center)
        .foregroundStyle(color)
        .padding(.horizontal, Tokens.Space.md)
        .padding(.vertical, Tokens.Space.xs)
        // The glass primary button's height, so the two can swap without a jump.
        .frame(maxWidth: .infinity, minHeight: Tokens.Space.touch + Tokens.Space.xs)
    }
}

#Preview("HoldToCommitButton") {
    @Previewable @State var committed = false

    VStack(spacing: Tokens.Space.sm) {
        HoldToCommitButton(isCommitted: $committed)
        HoldToCommitButton(isCommitted: .constant(true))
        HoldToCommitButton(isCommitted: .constant(false)).disabled(true)
        PrimaryButton("Reset", kind: .quiet) { committed = false }
    }
    .padding(Tokens.Space.md)
    .frame(maxHeight: .infinity)
    .kitRoot()
}
